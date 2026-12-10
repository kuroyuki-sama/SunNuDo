-- 수리비 계산 공식 (서버와 안내 화면이 같은 계산을 써요)
--
-- ★ 금액(숫자)을 바꾸려면 → config.lua 의 Config.Cost 를 고치세요
-- ★ 계산 방식(예: 야간 할증, 차종별 가격)을 바꾸려면 → 이 함수를 고치세요
--   이 함수 하나만 바꾸면 서버 정산과 화면에 뜨는 예상 금액이 같이 바뀌어요
--   engine / body : 차의 엔진 · 차체 체력 (1000 = 멀쩡, 0 = 완전히 망가짐)
--   tires         : 터진 타이어 수 (0~4)
function BndMechanicCost(engine, body, tires)
    local c = Config.Cost
    engine = math.max(0.0, math.min(tonumber(engine) or 1000.0, 1000.0))
    body   = math.max(0.0, math.min(tonumber(body)   or 1000.0, 1000.0))
    tires  = math.max(0, math.min(math.floor(tonumber(tires) or 0), 4))

    local eDmg = (1000.0 - engine) / 1000.0
    local bDmg = (1000.0 - body) / 1000.0
    if eDmg < Config.MinDamage and bDmg < Config.MinDamage and tires == 0 then return 0 end

    local total = c.Base + eDmg * c.Engine + bDmg * c.Body + tires * c.Tire
    return math.floor(total / c.Round + 0.5) * c.Round
end

-- 견인비 계산 공식
-- ★ 숫자(기본요금, km당 금액)를 바꾸려면 → config.lua 의 Config.TowFee 를 고치세요
-- ★ 계산 방식(예: 야간 할증)을 바꾸려면 → 이 함수를 고치세요
function BndTowCost(meters)
    local f = Config.TowFee
    local km = (tonumber(meters) or 0) / 1000.0
    local fee = f.Base + km * f.PerKm
    if fee < f.Min then fee = f.Min end
    return math.floor(fee / f.Round + 0.5) * f.Round
end