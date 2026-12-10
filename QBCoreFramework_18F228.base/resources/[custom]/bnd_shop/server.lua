local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, t) TriggerClientEvent('QBCore:Notify', src, msg, t or 'primary') end
local function commas(n) local s = tostring(math.floor(n)) local r repeat s, r = s:gsub('^(-?%d+)(%d%d%d)', '%1,%2') until r == 0 return s end

local BY = {}
for _, it in ipairs(Config.Items) do BY[it.item] = it end

-- 장바구니 사기: cart = { [아이템] = 개수 }, method = 'cash' | 'bank'
QBCore.Functions.CreateCallback('bnd_shop:server:buy', function(src, cb, cart, method)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or type(cart) ~= 'table' then return cb({ ok = false, error = '잠시 뒤에 다시 해 주세요.' }) end
    method = method == 'bank' and 'bank' or 'cash'
    -- 정말 가게 앞에 있는지
    local near = false
    local pos = GetEntityCoords(GetPlayerPed(src))
    for _, s in ipairs(Config.Stores) do
        if #(pos - vector3(s.clerk.x, s.clerk.y, s.clerk.z)) < 6.0 then near = true break end
    end
    if not near then return cb({ ok = false, error = '편의점 계산대 앞에서만 살 수 있어요.' }) end
    local list, total = {}, 0
    for item, n in pairs(cart) do
        local it = BY[item]
        n = math.floor(tonumber(n) or 0)
        if it and n > 0 then
            if n > Config.MaxEach then return cb({ ok = false, error = ('한 번에 %d개까지만 살 수 있어요.'):format(Config.MaxEach) }) end
            if not QBCore.Shared.Items[item] then return cb({ ok = false, error = it.label .. ' 아이템이 서버에 없어요. (관리자 확인 필요)' }) end
            list[#list + 1] = { item = item, n = n, label = it.label }
            total = total + it.price * n
        end
    end
    if #list == 0 then return cb({ ok = false, error = '살 물건을 골라 주세요.' }) end
    -- 가방에 들어가는지 먼저 확인
    for _, l in ipairs(list) do
        local ok, can = pcall(function() return exports['qb-inventory']:CanAddItem(src, l.item, l.n) end)
        if ok and can == false then return cb({ ok = false, error = '가방이 꽉 찼어요.' }) end
    end
    local money = P.PlayerData.money[method] or 0
    if money < total then
        return cb({ ok = false, error = ('%s이 모자라요. (%s원 필요)'):format(method == 'bank' and '통장 잔액' or '현금', commas(total)) })
    end
    if not P.Functions.RemoveMoney(method, total, 'bnd-shop') then return cb({ ok = false, error = '돈을 낼 수 없어요.' }) end
    local names = {}
    for _, l in ipairs(list) do
        local ok = pcall(function() exports['qb-inventory']:AddItem(src, l.item, l.n, false, false, 'bnd-shop') end)
        if ok then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[l.item], 'add', l.n)
            names[#names + 1] = ('%s %d개'):format(l.label, l.n)
        else
            P.Functions.AddMoney(method, BY[l.item].price * l.n, 'bnd-shop-refund')
        end
    end
    notify(src, ('%s 샀어요 · %s원 (%s)'):format(table.concat(names, ', '), commas(total), method == 'bank' and '카드' or '현금'), 'success')
    cb({ ok = true, cash = P.PlayerData.money.cash, bank = P.PlayerData.money.bank })
end)

QBCore.Functions.CreateCallback('bnd_shop:server:wallet', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    cb(P and { cash = P.PlayerData.money.cash or 0, bank = P.PlayerData.money.bank or 0 } or { cash = 0, bank = 0 })
end)

-- 붕대 쓰기
CreateThread(function()
    Wait(2000)
    -- 붕대는 원래 qb-ambulancejob 이 처리해요. 그 모드가 꺼져 있으면 여기서 대신해요
    --   (bnd_death 가 qb-ambulancejob 이름을 대신 맡고 있어서 'started' 로 보여도, bnd_death 면 여기서 처리해요)
    if GetResourceState('bnd_death') == 'started' or GetResourceState('qb-ambulancejob') ~= 'started' then
        QBCore.Functions.CreateUseableItem('bandage', function(src, item)
            TriggerClientEvent('bnd_shop:client:use', src, 'bandage')
        end)
    end
end)

local Using = {}
RegisterNetEvent('bnd_shop:server:used', function(kind)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or kind ~= 'bandage' then return end
    if (Using[src] or 0) > os.time() then return end
    Using[src] = os.time() + 2
    local ok, removed = pcall(function() return exports['qb-inventory']:RemoveItem(src, kind, 1, false, 'bnd-shop-use') end)
    if not ok or not removed then return notify(src, '가방에 없어요.', 'error') end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[kind], 'remove', 1)
    TriggerClientEvent('bnd_shop:client:heal', src, Config.BandageHeal)
end)

AddEventHandler('playerDropped', function() Using[source] = nil end)
