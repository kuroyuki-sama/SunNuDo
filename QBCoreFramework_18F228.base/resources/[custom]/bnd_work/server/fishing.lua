local QBCore = exports['qb-core']:GetCoreObject()
local F = Config.Fishing
local Pending = {}     -- [src] = { zone = 번호, at = 시작 시각 }
local lastCast = {}    -- [src] = 마지막 시작 시각

local function notifyP(src, msg, t, len)
    TriggerClientEvent('QBCore:Notify', src, msg, t or 'primary', len or 4000)
end

local function nearShop(src)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    for _, s in ipairs(F.Shops) do
        if #(GetEntityCoords(ped) - vector3(s.x, s.y, s.z)) <= 4.0 then return true end
    end
    return false
end

local function countItem(P, item)
    local it = P.Functions.GetItemByName(item)
    return it and it.amount or 0
end

-- 아이템을 실제로 넣고, 실패하면 콘솔에 알려요
local function give(src, P, item, amount)
    if not QBCore.Shared.Items[item] then
        print('[bnd_work] items.lua 에 없는 아이템이에요: ' .. item)
        return false
    end
    local ok = P.Functions.AddItem(item, amount or 1)
    if not ok then
        print('[bnd_work] 인벤토리에 넣지 못했어요: ' .. item)
        notifyP(src, '인벤토리가 가득 찼어요.', 'error')
        return false
    end
    TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add')
    return true
end

-- 낚시 시작 (낚싯대 · 구역 · 쿨타임 확인)
QBCore.Functions.CreateCallback('bnd_work:server:fishStart', function(src, cb, zi)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false, '낚시할 수 없어요.') end

    local z = F.Zones[tonumber(zi) or 0]
    local ped = GetPlayerPed(src)
    if not z or ped == 0 or #(GetEntityCoords(ped) - vector3(z.x, z.y, z.z)) > F.ZoneRadius + 1.0 then
        return cb(false, '낚시 구역 안에서만 낚시할 수 있어요.')
    end
    if countItem(P, 'fishingrod') <= 0 then return cb(false, '낚싯대가 있어야 낚시를 할 수 있어요.') end

    local now = os.time()
    if lastCast[src] and now - lastCast[src] < F.Cooldown then
        return cb(false, '잠시 뒤에 다시 낚시하세요.')
    end
    lastCast[src] = now
    local tired, why = WorkTired(src, true, 'fishing')
    if tired then return cb(false, why) end
    if WorkMark then WorkMark(src, 'fishing') end
    Pending[src] = { zone = tonumber(zi), at = now }
    cb(true)
end)

-- 낚시 결과
RegisterNetEvent('bnd_work:server:fishCatch', function(success)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local p = Pending[src]
    Pending[src] = nil
    if not P or not p then return end
    if not success then return notifyP(src, '물고기를 놓쳤어요.', 'error') end

    local roll = math.random(1, 100000)
    if roll <= F.Odds.fish then
        if give(src, P, 'fish', 1) then notifyP(src, '물고기를 낚았어요!', 'success') end
    elseif roll <= F.Odds.fish + F.Odds.money then
        if give(src, P, 'moneybundle', 1) then notifyP(src, '돈뭉치를 낚았어요!', 'success') end
    else
        if give(src, P, 'namgung_glasses', 1) then notifyP(src, '깨진 안경을 낚았어요... 이건 뭐지?', 'primary', 6000) end
    end
end)

-- 구매
RegisterNetEvent('bnd_work:server:fishBuy', function(item)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not nearShop(src) then return end
    if item ~= 'fishingrod' and item ~= 'fish' then return end
    if item == 'fishingrod' and countItem(P, 'fishingrod') > 0 then
        return notifyP(src, '이미 낚싯대가 있어요.', 'error')
    end

    local price = F.Prices[item]
    if not P.Functions.RemoveMoney('cash', price, 'bnd-fish-buy') then
        return notifyP(src, '현금이 부족해요.', 'error')
    end
    if give(src, P, item, 1) then
        notifyP(src, ('%s을(를) %s원에 샀어요.'):format(QBCore.Shared.Items[item].label, price), 'success')
    else
        P.Functions.AddMoney('cash', price, 'bnd-fish-buy-refund')
    end
end)

-- 판매 (all = true 면 전부, false 면 1개)
RegisterNetEvent('bnd_work:server:fishSell', function(item, all)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not nearShop(src) then return end
    if item ~= 'fish' and item ~= 'namgung_glasses' then return end

    local have = countItem(P, item)
    if have <= 0 then return notifyP(src, '팔 물건이 없어요.', 'error') end
    local n = all and have or 1

    if not P.Functions.RemoveItem(item, n) then return notifyP(src, '판매하지 못했어요.', 'error') end
    TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'remove')
    local total = n * F.Prices[item]
    P.Functions.AddMoney('cash', total, 'bnd-fish-sell')
    notifyP(src, ('%s %d개를 팔아서 %s원을 받았어요.'):format(QBCore.Shared.Items[item].label, n, total), 'success')
end)

-- 돈뭉치 사용
QBCore.Functions.CreateUseableItem('moneybundle', function(src, item)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    if not P.Functions.RemoveItem('moneybundle', 1, item.slot) then return end
    P.Functions.AddMoney('cash', F.CashBundle, 'bnd-moneybundle')
    notifyP(src, ('돈뭉치를 사용해서 %s원을 받았어요.'):format(F.CashBundle), 'success')
end)

AddEventHandler('playerDropped', function()
    Pending[source] = nil
end)