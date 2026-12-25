-- 차량 부품 상점 (서버): 폐타이어 팔기 · 새 타이어 사기
local QBCore = exports['qb-core']:GetCoreObject()
local T = Config.Tire

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function box(src, item, kind) TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], kind, 1) end

function BndTireCount(src, item) return exports['qb-inventory']:GetItemCount(src, item) or 0 end
-- 타이어를 하나 더 들 수 있는지 (양손으로 들어야 해서 폐타이어 + 새 타이어 합쳐 MaxTires 개까지)
function BndTireRoom(src, item)
    if BndTireCount(src, T.OldItem) + BndTireCount(src, T.NewItem) + BndTireCount(src, T.UsedItem) >= T.MaxTires then
        return false, ('타이어는 %d개까지만 들 수 있어요. 트렁크에 넣거나 부품 상점에 파세요.'):format(T.MaxTires)
    end
    if not exports['qb-inventory']:CanAddItem(src, item, 1) then return false, '가방이 꽉 찼거나 너무 무거워요.' end
    return true
end
function BndTireGive(src, item)
    if not exports['qb-inventory']:AddItem(src, item, 1, false, nil, 'bnd_salvage') then return false end
    box(src, item, 'add')
    return true
end
function BndTireTake(src, item)
    if not exports['qb-inventory']:RemoveItem(src, item, 1, false, 'bnd_salvage') then return false end
    box(src, item, 'remove')
    return true
end

function BndHasStand(src) return not Config.StandItem or BndTireCount(src, Config.StandItem) > 0 end

-- 물건 사기: 현금 먼저, 모자라면 은행
local function buy(src, P, item, price, label)
    local m = P.PlayerData.money
    local pay = (m.cash or 0) >= price and 'cash' or (m.bank or 0) >= price and 'bank' or nil
    if not pay or not P.Functions.RemoveMoney(pay, price, 'bnd-parts-buy') then return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(price)), 'error') end
    if not BndTireGive(src, item) then
        P.Functions.AddMoney(pay, price, 'bnd-parts-refund')
        return notify(src, '가방에 넣지 못해서 돈을 돌려드렸어요.', 'error')
    end
    notify(src, ('%s 샀어요. (%s · %s)'):format(label, won(price), pay == 'cash' and '현금' or '은행'), 'success')
end

-- 가방에서 타이어 사용: 손에 들기 · 넣기
for _, item in ipairs({ T.OldItem, T.NewItem, T.UsedItem, Config.Door.Item or nil }) do
    QBCore.Functions.CreateUseableItem(item, function(src) TriggerClientEvent('bnd_salvage:client:holdTire', src, item) end)
end

RegisterNetEvent('bnd_salvage:server:parts', function(act, n)
    local src = source
    local s, P = Config.PartsShops[tonumber(n) or 0], QBCore.Functions.GetPlayer(src)
    if not s or not P then return end
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(s.pos.x, s.pos.y, s.pos.z)) > 6.0 then return notify(src, '부품 상점 직원 옆에서 해 주세요.', 'error') end
    if act == 'sell' then
        if BndTireCount(src, T.OldItem) < 1 then return notify(src, '팔 폐타이어가 없어요.', 'error') end
        if not BndTireTake(src, T.OldItem) then return end
        P.Functions.AddMoney('cash', T.SellPrice, 'bnd-parts-sell')
        notify(src, ('폐타이어를 %s에 팔았어요.'):format(won(T.SellPrice)), 'success')
    elseif act == 'buy' then
        local ok, why = BndTireRoom(src, T.NewItem)
        if not ok then return notify(src, why, 'error') end
        buy(src, P, T.NewItem, T.BuyPrice, '새 타이어를')
    elseif act == 'door' and Config.Door.Item then
        if BndTireCount(src, Config.Door.Item) >= Config.Door.Max then return notify(src, ('문은 %d개까지만 들 수 있어요.'):format(Config.Door.Max), 'error') end
        if not exports['qb-inventory']:CanAddItem(src, Config.Door.Item, 1) then return notify(src, '가방이 꽉 찼거나 너무 무거워요.', 'error') end
        buy(src, P, Config.Door.Item, Config.Door.Price, '새 문을')
    elseif act == 'stand' and Config.StandItem then
        if BndHasStand(src) then return notify(src, '안전말목이 이미 있어요. 한 번 사면 계속 쓸 수 있어요.', 'error') end
        if not exports['qb-inventory']:CanAddItem(src, Config.StandItem, 1) then return notify(src, '가방이 꽉 찼거나 너무 무거워요.', 'error') end
        buy(src, P, Config.StandItem, Config.StandPrice, '안전말목 세트를')
    end
end)

-- 직원 자리 저장  /partspoint 번호
QBCore.Commands.Add('partspoint', '차량 부품 상점 직원 자리를 내 위치로 저장 (관리자)', {
    { name = '번호', help = '1 번튼 · 2 공항 · 3 68번 도로' },
}, false, function(src, args)
    local n = tonumber(args[1])
    local s = n and Config.PartsShops[n]
    if not s then return notify(src, ('번호는 1~%d 예요. 예: /partspoint 1'):format(#Config.PartsShops), 'error') end
    local ped = GetPlayerPed(src)
    local p, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function()
        return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('PartsShops.%d.pos'):format(n), { x = p.x, y = p.y, z = p.z, w = h })
    end)
    if not ok then
        s.pos = vector4(p.x, p.y, p.z, h)
        TriggerClientEvent('bnd_salvage:client:partsMoved', -1, n, s.pos)
        return notify(src, '자리를 바꿨어요. (bnd_dev 가 꺼져 있어서 재시작하면 돌아가요)', 'primary')
    end
    notify(src, ('%s 직원 자리를 저장했어요. 직원은 내가 바라보는 방향을 봐요.'):format(s.name), 'success')
end, 'admin')
