-- 요금 계산 공식 (서버와 미터기 화면이 같은 계산을 써요)
--
-- ★ 금액(숫자)을 바꾸려면 → config.lua 의 Config.Fare 를 고치세요
-- ★ 계산 방식(예: 시간당 요금 추가, 야간 할증)을 바꾸려면 → 이 함수를 고치세요
--   이 함수 하나만 바꾸면 서버 정산과 화면 표시가 같이 바뀌어요
function BndTaxiFare(meters)
    local f = Config.Fare
    local km = (tonumber(meters) or 0) / 1000.0
    local fare = f.Base + km * f.PerKm
    if fare < f.Min then fare = f.Min end
    return math.floor(fare / f.Round + 0.5) * f.Round
end