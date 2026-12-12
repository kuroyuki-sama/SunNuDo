-- 요금 계산 공식 (서버와 미터기 화면이 같은 계산을 써요)
--
-- ★ 금액(숫자)을 바꾸려면 → config.lua 의 Config.Fare 를 고치세요
-- ★ 할증 비율을 바꾸려면 → config.lua 의 Config.SurchargeRate 를 고치세요
-- meters : 전체 이동 거리(m)
-- surgeMeters : 그중 할증이 켜져 있던 거리(m)
function BndTaxiFare(meters, surgeMeters)
    local f = Config.Fare
    local total = math.max(tonumber(meters) or 0, 0)
    local surge = math.min(math.max(tonumber(surgeMeters) or 0, 0), total)
    local normal = total - surge
    local km = normal / 1000.0 + (surge / 1000.0) * (1.0 + Config.SurchargeRate)
    local fare = f.Base + km * f.PerKm
    if fare < f.Min then fare = f.Min end
    return math.floor(fare / f.Round + 0.5) * f.Round
end