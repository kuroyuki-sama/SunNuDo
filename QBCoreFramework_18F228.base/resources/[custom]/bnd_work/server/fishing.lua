local QBCore = exports['qb-core']:GetCoreObject()
local F = Config.Fishing
local lastCast = {}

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

local function giveItem(src, P, item, amount)
    P.Functions.AddItem(item, amount)
    TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add')
end

-- 낚시 결과 (클라이언트 미니게임 성공 여부를 받아서 확률로 아이템 지급)
RegisterNetEvent('bnd_work:server:fishCatch', function(zi, success)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end

    local now = os.time()
    if lastCast[src] and now - lastCast[src] < F.Cooldown then return end
    lastCast[src] = now

    local z = F.Zones[tonumber(zi) or 0]
    local ped = GetPlayerPed(src)
    if not z or ped == 0 or #(GetEntityCoords(ped) - vector3(z.x, z.y, z.z)) > F.ZoneRadius + 5.0 then return end
    if not P.Functions.GetItemByName('fishingrod') then return notifyP(src, '낚싯대가 필요해요.', 'error') end
    if not success then return notifyP(src, '물고기를 놓쳤어요.', 'error') end

    local roll = math.random(1, 100000)
    if roll <= F.Odds.fish then
        giveItem(src, P, 'fish', 1)
        notifyP(src, '물고기를 낚았어요!', 'success')
    elseif roll <= F.Odds.fish + F.Odds.money then
        giveItem(src, P, 'moneybundle', 1)
        notifyP(src, '돈뭉치를 낚았어요!', 'success')
    else
        giveItem(src, P, 'namgung_glasses', 1)
        notifyP(src, '깨진 안경을 낚았어요... 이건 뭐지?', 'primary', 6000)
    end
end)

-- 구매 (낚싯대는 한 개만, 물고기는 1마리씩)
RegisterNetEvent('bnd_work:server:fishBuy', function(item)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not nearShop(src) then return end
    if item ~= 'fishingrod' and item ~= 'fish' then return end

    if item == 'fishingrod' and P.Functions.GetItemByName('fishingrod') then
        return notifyP(src, '이미 낚싯대가 있어요.', 'error')
    end
    local price = F.Prices[item]
    if not P.Functions.RemoveMoney('cash', price, 'bnd-fish-buy') then
        return notifyP(src, '현금이 부족해요.', 'error')
    end
    giveItem(src, P, item, 1)
    notifyP(src, ('%s을(를) %s원에 샀어요.'):format(QBCore.Shared.Items[item].label, price), 'success')
end)

-- 판매 (해당 아이템을 전부 팔아요)
RegisterNetEvent('bnd_work:server:fishSell', function(item)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not nearShop(src) then return end
    if item ~= 'fish' and item ~= 'namgung_glasses' then return end

    local it = P.Functions.GetItemByName(item)
    local n = it and it.amount or 0
    if n <= 0 then return notifyP(src, '팔 물건이 없어요.', 'error') end

    P.Functions.RemoveItem(item, n)
    TriggerClientEvent('inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'remove')
    local total = n * F.Prices[item]
    P.Functions.AddMoney('cash', total, 'bnd-fish-sell')
    notifyP(src, ('%s %d개를 팔아서 %s원을 받았어요.'):format(QBCore.Shared.Items[item].label, n, total), 'success')
end)

-- 돈뭉치 사용: 현금 지급
QBCore.Functions.CreateUseableItem('moneybundle', function(src, item)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    if not P.Functions.RemoveItem('moneybundle', 1, item.slot) then return end
    P.Functions.AddMoney('cash', F.CashBundle, 'bnd-moneybundle')
    notifyP(src, ('돈뭉치를 사용해서 %s원을 받았어요.'):format(F.CashBundle), 'success')
end)

AddEventHandler('playerDropped', function() lastCast[source] = nil end)