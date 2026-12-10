local QBCore = exports['qb-core']:GetCoreObject()

local function commas(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

-- 주유가 끝나면 돈 내기 (넣은 만큼만)
QBCore.Functions.CreateCallback('bnd_fuel:server:pay', function(src, cb, percent, method)
    local P = QBCore.Functions.GetPlayer(src)
    percent = math.floor(tonumber(percent) or 0)
    if not P or percent < 1 or percent > 100 then return cb({ ok = false, error = '잘못된 주유량이에요.' }) end
    method = method == 'bank' and 'bank' or 'cash'
    local price = percent * Config.PricePerPercent
    if (P.PlayerData.money[method] or 0) < price then
        return cb({ ok = false, error = ('%s이 모자라요. (%s원 필요)'):format(method == 'bank' and '통장 잔액' or '현금', commas(price)) })
    end
    if not P.Functions.RemoveMoney(method, price, 'bnd-fuel') then return cb({ ok = false, error = '돈을 낼 수 없어요.' }) end
    TriggerClientEvent('QBCore:Notify', src, ('기름 %d%% 주유 · %s원 (%s)'):format(percent, commas(price), method == 'bank' and '카드' or '현금'), 'success', 5000)
    cb({ ok = true, price = price })
end)

-- 서버에서 기름 확인 · 설정 (다른 모드용)
local function getFuel(veh)
    local st = Entity(veh).state
    return st and st.fuel or 50.0
end
local function setFuel(veh, v)
    v = math.max(0.0, math.min(100.0, tonumber(v) or 0.0))
    Entity(veh).state:set('fuel', v, true)
end
exports('GetFuel', getFuel)
exports('SetFuel', setFuel)
AddEventHandler('__cfx_export_LegacyFuel_GetFuel', function(setCB) setCB(getFuel) end)
AddEventHandler('__cfx_export_LegacyFuel_SetFuel', function(setCB) setCB(setFuel) end)
