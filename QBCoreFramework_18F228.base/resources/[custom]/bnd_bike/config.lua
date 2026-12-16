Config = {}

-- 따릉이처럼: 빌릴 때는 돈을 안 내고, 반납할 때 탄 시간만큼 계좌에서 빠져요 (계좌는 마이너스도 돼요)
Config.Unit = 1                 -- 요금을 몇 분마다 매길지 (1 = 분당 요금 · 처음 1분도 한 번으로 쳐요)
Config.MaxMinutes = 240         -- 요금은 이 시간까지만 올라가요
Config.LostFee = 50000          -- 자전거를 잃어버리면 (부서짐 · 사라짐 · 분실 신고) 이용 요금에 더해요
Config.Blips = true
Config.SpeedPercent = 40        -- 자전거(모든 자전거) 힘 +N%, 0 이면 꺼짐

Config.Bikes = {   -- rate: Config.Unit 분마다 요금
    { model = 'cruiser',  label = '크루저 (편한 자전거)',    rate = 2000 },
    { model = 'bmx',      label = 'BMX (묘기용)',            rate = 2500 },
    { model = 'fixter',   label = '픽시 (가볍고 빠름)',      rate = 3500 },
    { model = 'scorcher', label = '산악자전거 (산길에 강함)', rate = 4500 },
    { model = 'tribike',  label = '로드 자전거 (가장 빠름)',  rate = 6000 },
}

-- 처음 기본 대여소. 관리자는 게임 안에서 /bikeadd, /bikedel 로 더하고 뺄 수 있어요.
Config.Stations = {
    { label = '레기온 광장', coords = vector4(215.0, -920.0, 30.7, 330.0) },
    { label = '베스푸치 해변', coords = vector4(-1198.0, -1555.0, 4.4, 120.0) },
    { label = '델 페로 부두', coords = vector4(-1615.0, -1045.0, 13.1, 50.0) },
    { label = '필박스 병원', coords = vector4(293.0, -600.0, 43.2, 70.0) },
}
