-- 수리비 계산 공식 (서버와 안내 화면이 같은 계산을 써요)
--
-- ★ 금액(숫자)을 바꾸려면 → config.lua 의 Config.Cost 를 고치세요
-- ★ 계산 방식(예: 야간 할증, 차종별 가격)을 바꾸려면 → 이 함수를 고치세요
--   이 함수 하나만 바꾸면 서버 정산과 화면에 뜨는 예상 금액이 같이 바뀌어요
--   engine / body : 차의 엔진 · 차체 체력 (1000 = 멀쩡, 0 = 완전히 망가짐)
--   tires         : 터진 타이어 수 (0~4)
--   model         : 차 모델 해시 (qb-core 차량 목록의 값으로 엔진 · 차체 수리비가 비례해요, 목록에 없으면 기본값)

-- 차 값 (qb-core 차량 목록). 서버와 게임이 해시를 부호 있게/없게 줄 수 있어서 둘 다 찾아요
function BndVehiclePrice(model)
    model = tonumber(model)
    if not model then return 0 end
    local ok, hashes = pcall(function() return exports['qb-core']:GetCoreObject().Shared.VehicleHashes end)
    if not ok or type(hashes) ~= 'table' then return 0 end
    local v = hashes[model] or hashes[model - 4294967296] or hashes[model + 4294967296]
    return v and tonumber(v.price) or 0
end

function BndMechanicCost(engine, body, tires, model)
    local c = Config.Cost
    local price = BndVehiclePrice(model)
    engine = math.max(0.0, math.min(tonumber(engine) or 1000.0, 1000.0))
    body   = math.max(0.0, math.min(tonumber(body)   or 1000.0, 1000.0))
    tires  = math.max(0, math.min(math.floor(tonumber(tires) or 0), 4))

    local eDmg = (1000.0 - engine) / 1000.0
    local bDmg = (1000.0 - body) / 1000.0
    if eDmg < Config.MinDamage and bDmg < Config.MinDamage and tires == 0 then return 0 end

    local eFull = math.max(c.Engine, price * (c.EngineRate or 0))
    local bFull = math.max(c.Body, price * (c.BodyRate or 0))
    local total = c.Base + eDmg * eFull + bDmg * bFull + tires * c.Tire
    return math.floor(total / c.Round + 0.5) * c.Round
end
