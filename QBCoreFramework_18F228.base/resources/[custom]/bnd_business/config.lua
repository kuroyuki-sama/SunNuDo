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
        hub = vector4(-1222.0, -1505.0, 4.4, 120.0),
        -- ped = 's_m_m_chef_01',
        blip = { sprite = 93, colour = 47 },
    },
    {
        id = 'rest_2',
        label = '김밥천국',
        hubLabel = '김밥천국',
        hub = vector4(-1638.0, -1066.0, 13.1, 50.0),
        -- ped = 's_m_m_chef_01',
        blip = { sprite = 93, colour = 47 },
    },
}