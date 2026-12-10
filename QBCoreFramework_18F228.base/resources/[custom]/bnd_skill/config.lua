Config = {}

-- 숙련도 종류 (직업 모드가 이 영어 이름으로 경험치를 줘요)
Config.Skills = {
    truck = { label = '트럭 운송', icon = '🚛' },
    parcel = { label = '물류센터', icon = '📦' },
}

-- 레벨별 필요한 누적 경험치 (1레벨 0부터 시작)
Config.Levels = { 0, 300, 700, 1300, 2100, 3100, 4400, 6000, 8000, 10500 }   -- 최고 10레벨

-- 레벨이 하나 오를 때마다 돈을 이만큼 더 받아요 (0.05 = 5%)
Config.PayBonusPerLevel = 0.05
