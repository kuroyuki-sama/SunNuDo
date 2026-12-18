Config = {}

-- 사업체 = 합법적인 사업체 그룹 (bnd_group 이 구성원 · 계급 · 공지 · 채팅 · 공용 계좌 · 인사를 관리해요)
--   사업장(아래 목록) 앞 직원 NPC 에게 말을 걸어 인수해요 → 산 사람이 사장
--   직원 고용 · 해고 · 계급 · 폐업은 휴대폰 [사업체] 앱 (그룹 MDT)에서 해요
Config.BusinessCost = 100000000      -- 사업장 인수 비용 (원 · 현금 또는 계좌)
Config.PayFrom = { 'cash', 'bank' } -- 이 순서로 빠져요
Config.NameMin, Config.NameMax = 2, 16   -- 사업체 이름 (인수할 때 꼭 정해요 · 갱단 창설처럼)
Config.MinFounders = 2       -- 창업 인원 (사장 포함) · 이만큼 있어야 인수 · 그 뒤 직원은 MDT [인사 관리] 에서 고용
Config.FoundRadius = 15.0    -- 관리인에게서 이 거리 안에 있는 사람만 창업 멤버
Config.MinCookLevel = 3
--   bnd_party 가 켜져 있으면: 파티장이 인수 · 가게 앞에 온 파티원이 창업 멤버 (파티 = 동의)
--   bnd_party 가 꺼져 있으면: 관리인 근처에 있는 사업체 없는 사람이 창업 멤버

-- 자리 옮기기
--   관리인 NPC (인수 창): 관리자 /bizpoint 번호   → 지금 서 있는 자리 · 바라보는 방향 (서버에 저장돼요)
--   카운터 · 주방 (인수 후): 사장 /사업체카운터 · /사업체주방 번호  (관리자 권한 직급도 돼요)
Config.MoveRadius = 40.0   -- 사장은 가게 관리인 자리에서 이 거리 안에서만 옮길 수 있어요

-- 사업장 (선누도 서버에 있는 음식점 2곳)
Config.Businesses = {
    {
        id = 'rest_1',
        label = '햄버거가게',
        cook = 3,          -- bnd_cook Config.Restaurants 번호 (업앤아톰 버거) · 카운터 · 주방 자리
        hubLabel = '햄버거가게',
        hub = vector4(79.52, 273.80, 110.21, 157.53),
        ped = 'a_m_y_business_02',   -- 관리인 모델 (정장) · 안 맞으면 자동으로 다른 모델
        blip = { sprite = 93, colour = 47 },
    },
    {
        id = 'rest_2',
        label = '김밥천국',
        cook = 4,          -- 모레오 타코 자리
        hubLabel = '김밥천국',
        hub = vector4(-1169.04, -1268.93, 6.12, 114.47),
        ped = 'a_m_y_business_02',   -- 관리인 모델 (정장) · 안 맞으면 자동으로 다른 모델
        blip = { sprite = 93, colour = 47 },
    },
    {
        id = 'tuning',     -- bnd_tuning 이 이 id 로 직원을 찾아요 (바꾸지 마세요)
        label = '튜닝샵',
        hubLabel = '튜닝샵 (LS 커스텀 3곳)',   -- 사업체 하나 = LS 커스텀 3곳 전부 · 요리 조건 없음
        hub = vector4(-345.6, -131.0, 39.0, 160.0),   -- 번튼 LS 커스텀 옆 (추정값 · /bizpoint 3 으로 맞추기)
        ped = 'a_m_y_business_02',
        blip = { sprite = 72, colour = 47 },
    },
}
