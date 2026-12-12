Config = {}

Config.Deposit = 100000          -- 보증금 (반납하면 돌려받아요)
Config.Blips = true
Config.SpeedPercent = 40        -- 자전거(모든 자전거) 힘 +N%, 0 이면 꺼짐

Config.Bikes = {
    { model = 'cruiser',  label = '크루저 (편한 자전거)',    fee = 20000 },
    { model = 'bmx',      label = 'BMX (묘기용)',            fee = 25000 },
    { model = 'fixter',   label = '픽시 (가볍고 빠름)',      fee = 35000 },
    { model = 'scorcher', label = '산악자전거 (산길에 강함)', fee = 45000 },
    { model = 'tribike',  label = '로드 자전거 (가장 빠름)',  fee = 60000 },
}

-- 처음 기본 대여소. 관리자는 게임 안에서 /bikeadd, /bikedel 로 더하고 뺄 수 있어요.
Config.Stations = {
    { label = '레기온 광장', coords = vector4(215.0, -920.0, 30.7, 330.0) },
    { label = '베스푸치 해변', coords = vector4(-1198.0, -1555.0, 4.4, 120.0) },
    { label = '델 페로 부두', coords = vector4(-1615.0, -1045.0, 13.1, 50.0) },
    { label = '필박스 병원', coords = vector4(293.0, -600.0, 43.2, 70.0) },
}
