Config = {}

-- 사업체 = 합법적인 사업체 그룹 (bnd_group 이 구성원 · 계급 · 공지 · 채팅 · 공용 계좌 · 인사를 관리해요)
--   사업장(아래 목록) 앞 직원 NPC 에게 말을 걸어 인수해요 → 산 사람이 사장
--   직원 고용 · 해고 · 계급 · 폐업은 휴대폰 [사업체] 앱 (그룹 MDT)에서 해요
Config.BusinessCost = 5000000      -- 사업장 인수 비용 (원 · 현금 또는 계좌)
Config.PayFrom = { 'cash', 'bank' } -- 이 순서로 빠져요
Config.NameMin, Config.NameMax = 2, 16   -- 사업체 이름 (인수할 때 정해요 · 비우면 사업장 이름)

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
        ped = 's_m_m_chef_01',
        blip = { sprite = 93, colour = 47 },
    },
    {
        id = 'rest_2',
        label = '김밥천국',
        cook = 4,          -- 모레오 타코 자리
        hubLabel = '김밥천국',
        hub = vector4(-1169.04, -1268.93, 6.12, 114.47),
        ped = 's_m_m_chef_01',
        blip = { sprite = 93, colour = 47 },
    },
}
