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

-- 견적서 (항목별) · 합계는 BndMechanicCost
--   tuning : 그 차의 튜닝 가치 (bnd_tuning VehicleValue · 서버만 알아요) → 차 값에 더해서 계산
function BndMechanicQuote(engine, body, tires, model, tuning)
    local c = Config.Cost
    local price = BndVehiclePrice(model) + math.max(0, tonumber(tuning) or 0)
    engine = math.max(0.0, math.min(tonumber(engine) or 1000.0, 1000.0))
    body   = math.max(0.0, math.min(tonumber(body)   or 1000.0, 1000.0))
    tires  = math.max(0, math.min(math.floor(tonumber(tires) or 0), 4))

    local eDmg = (1000.0 - engine) / 1000.0
    local bDmg = (1000.0 - body) / 1000.0
    if eDmg < Config.MinDamage and bDmg < Config.MinDamage and tires == 0 then return nil end

    -- 비싼 차일수록 가파르게 오르는 추가 수리비
    local extra = 0
    if price > 0 and (c.PriceRef or 0) > 0 then extra = (c.PriceExtra or 0) * (price / c.PriceRef) ^ (c.PricePow or 1) end
    local share = c.EngineShare or 0.5
    local r = function(v) return math.floor(v / c.Round + 0.5) * c.Round end
    local q = {
        base = r(c.Base),
        engine = r(eDmg * (c.Engine + extra * share)),
        body = r(bDmg * (c.Body + extra * (1 - share))),
        tires = tires, tire = r(tires * c.Tire),
        price = price,
        engineHp = math.floor(engine / 10), bodyHp = math.floor(body / 10),
    }
    q.total = q.base + q.engine + q.body + q.tire
    return q
end

function BndMechanicCost(engine, body, tires, model, tuning)
    local q = BndMechanicQuote(engine, body, tires, model, tuning)
    return q and q.total or 0
end
