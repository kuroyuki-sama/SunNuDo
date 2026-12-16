Config = {}

-- 사업체 설립 비용 (원화 기준, 달러 단위의 1000배)
-- 예: 5000 = 500만원 (5000 * 1000원)
Config.BusinessCost = 5000

-- 인원 제한
Config.MaxMembers = 8
Config.MinMembers = 2

-- 사업체 슬롯 (선누도 서버에 있는 음식점 2곳)
Config.Businesses = {
    {
        id = 'rest_1',
        label = '햄버거가게',
        hubLabel = '햄버거가게',
        hub = vector4(79.52, 273.80, 110.21, 157.53),
        ped = 's_m_m_chef_01',
        blip = { sprite = 93, colour = 47 },
    },
    {
        id = 'rest_2',
        label = '김밥천국',
        hubLabel = '김밥천국',
        hub = vector4(-1169.04, -1268.93, 6.12, 114.47),
        ped = 's_m_m_chef_01',
        blip = { sprite = 93, colour = 47 },
    },
}
Config.MinCookLevel = 3     -- 사업체를 인수하려면 필요한 요리 전문성 레벨 (bnd_skill 'cook')