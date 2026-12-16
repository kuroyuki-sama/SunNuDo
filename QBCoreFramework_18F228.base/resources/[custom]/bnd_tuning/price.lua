-- 튜닝 값 계산 (서버 결제와 화면에 보이는 값이 같은 계산을 써요)
--   carPrice : 차 값 (0 이면 Config.UnknownCarPrice)
--   key, v   : Config.Parts 의 key 와 고른 값 (단계 -1~ · 켜기 true/false · 틴트/색 번호)
--   틀린 값이면 nil

local function allowed(list, v)
    for _, it in ipairs(list) do if it.id == v then return true end end
    return false
end

function BndTuningPart(key)
    for _, p in ipairs(Config.Parts) do if p.key == key then return p end end
end

function BndTuningPartCost(carPrice, key, v)
    local p = BndTuningPart(key)
    if not p then return nil end
    carPrice = tonumber(carPrice) or 0
    if carPrice <= 0 then carPrice = Config.UnknownCarPrice end
    local r = math.max(1, Config.Round or 1)
    local function priced(rate) return math.floor(math.min(Config.MaxPartPrice or math.huge, math.max(p.min or 0, carPrice * rate)) / r + 0.5) * r end
    if p.kind == 'level' then
        v = tonumber(v)
        if not v or v ~= math.floor(v) or v < -1 or v > #p.rate - 1 then return nil end
        return v == -1 and 0 or priced(p.rate[v + 1])
    elseif p.kind == 'toggle' then
        if type(v) ~= 'boolean' then return nil end
        return v and priced(p.rate[1]) or 0
    elseif p.kind == 'tint' then
        return allowed(Config.Tints, tonumber(v)) and p.price or nil
    elseif p.kind == 'color' then
        return allowed(Config.Colors, tonumber(v)) and p.price or nil
    end
end

-- 장바구니 전체 (바꾼 것만 들어 있어요) · 틀린 게 하나라도 있으면 nil
function BndTuningCost(carPrice, cart)
    if type(cart) ~= 'table' then return nil end
    local total, n = 0, 0
    for key, v in pairs(cart) do
        local c = BndTuningPartCost(carPrice, key, v)
        if not c then return nil end
        total, n = total + c, n + 1
        if n > #Config.Parts then return nil end
    end
    return total
end

-- 지금 달린 튜닝의 값 (튜닝샵에서 지금 사면 얼마인지 · 색 빼고) · props = QBCore 차 속성 (player_vehicles.mods)
--   예전 방탄 3~5단계는 지금 파는 가장 높은 단계 값으로 쳐요
local PROP = { engine = 'modEngine', brakes = 'modBrakes', transmission = 'modTransmission', suspension = 'modSuspension', armor = 'modArmor',
    turbo = 'modTurbo', xenon = 'modXenon', tint = 'windowTint' }
function BndTuningValue(carPrice, props)
    if type(props) ~= 'table' then return 0 end
    local total = 0
    for _, p in ipairs(Config.Parts) do
        local v = PROP[p.key] and props[PROP[p.key]]
        if p.kind == 'level' and tonumber(v) and v >= 0 then
            total = total + BndTuningPartCost(carPrice, p.key, math.min(math.floor(v), #p.rate - 1))
        elseif p.kind == 'toggle' and (v == true or v == 1) then
            total = total + BndTuningPartCost(carPrice, p.key, true)
        elseif p.kind == 'tint' and tonumber(v) and v > 0 then
            total = total + (p.price or 0)
        end
    end
    return total
end
