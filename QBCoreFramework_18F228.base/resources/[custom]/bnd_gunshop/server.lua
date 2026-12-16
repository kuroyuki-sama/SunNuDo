local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end

local function itemOf(name)
    for _, it in ipairs(Config.Items) do if it.item == name then return it end end
end

-- 목록 (가방에 없는 아이템은 빼요)
QBCore.Functions.CreateCallback('bnd_gunshop:server:catalog', function(src, cb)
    local list = {}
    for _, it in ipairs(Config.Items) do
        if QBCore.Shared.Items[it.item] then
            list[#list + 1] = { item = it.item, label = it.label, kind = it.kind, kindLabel = Config.KindNames[it.kind] or it.kind, price = it.price, desc = it.desc or '',
                photo = (it.kind ~= 'ammo' and it.kind ~= 'gear' and Config.WeaponImageUrl) and Config.WeaponImageUrl:format(it.item:upper()) or nil }
        else
            print(('^3[bnd_gunshop] %s 은(는) qb-core 아이템에 없어서 목록에서 뺐어요.^7'):format(it.item))
        end
    end
    local P = QBCore.Functions.GetPlayer(src)
    local lic = P and (P.PlayerData.metadata.licences or {}).weapon == true
    cb({ items = list, needLicense = Config.RequireLicense == true, hasLicense = lic, maxAmmo = Config.MaxAmmoPerBuy })
end)

local Busy = {}
RegisterNetEvent('bnd_gunshop:server:buy', function(shopId, itemName, qty)
    local src = source
    if Busy[src] then return end
    Busy[src] = true
    local ok, err = pcall(function()
        local s = Config.Shops[tostring(shopId or '')]
        if not s then return end
        local me = GetEntityCoords(GetPlayerPed(src))
        if #(me - vector3(s.pos.x, s.pos.y, s.pos.z)) > 8.0 then return notify(src, '점원 앞에서만 살 수 있어요.', 'error') end
        local it = itemOf(tostring(itemName or ''))
        if not it or not QBCore.Shared.Items[it.item] then return notify(src, '파는 물건이 아니에요.', 'error') end
        local P = QBCore.Functions.GetPlayer(src)
        if not P then return end
        local n = 1
        if it.kind == 'ammo' then n = math.max(1, math.min(Config.MaxAmmoPerBuy, math.floor(tonumber(qty) or 1))) end
        if it.kind ~= 'ammo' and it.kind ~= 'gear' and Config.RequireLicense and (P.PlayerData.metadata.licences or {}).weapon ~= true then
            return notify(src, '총기 면허가 있어야 총을 살 수 있어요.', 'error')
        end
        local price = it.price * n
        local payType
        if (P.PlayerData.money[Config.MoneyType] or 0) >= price then payType = Config.MoneyType
        elseif (P.PlayerData.money.cash or 0) >= price then payType = 'cash'
        else return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(price)), 'error') end
        -- 가방에 들어가는지 먼저 확인
        local can, why = exports['qb-inventory']:CanAddItem(src, it.item, n)
        if not can then return notify(src, why == 'weight' and '가방이 너무 무거워요.' or '가방에 빈칸이 없어요.', 'error') end
        if not P.Functions.RemoveMoney(payType, price, 'bnd-gunshop-' .. it.item) then return notify(src, '결제하지 못했어요.', 'error') end
        if not exports['qb-inventory']:AddItem(src, it.item, n, false, false, 'bnd_gunshop') then
            P.Functions.AddMoney(payType, price, 'bnd-gunshop-refund')
            return notify(src, '가방에 넣지 못해서 돈을 돌려드렸어요.', 'error')
        end
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[it.item], 'add', n)
        print(('[bnd_gunshop] %s(%s) 가 %s %s 에서 %s x%d 를 %s 에 샀어요'):format(GetPlayerName(src) or src, P.PlayerData.citizenid, s.name, payType, it.item, n, won(price)))
        notify(src, n > 1 and ('%s %d상자를 샀어요. (%s)'):format(it.label, n, won(price)) or ('%s을(를) 샀어요. (%s)'):format(it.label, won(price)), 'success')
    end)
    if not ok then
        print('^1[bnd_gunshop] ' .. tostring(err) .. '^7')
        notify(src, '오류가 났어요. 잠시 후 다시 해 주세요.', 'error')
    end
    Busy[src] = nil
end)

-- 점원 자리 저장  /gunshoppoint south|north
QBCore.Commands.Add('gunshoppoint', '총기 상점 점원 자리를 내 위치로 저장 (관리자)', {
    { name = '상점', help = 'south (남부) · north (북부)' },
}, false, function(src, args)
    local id = tostring(args[1] or '')
    local s = Config.Shops[id]
    if not s then return notify(src, '예: /gunshoppoint south · /gunshoppoint north', 'primary') end
    local ped = GetPlayerPed(src)
    local p, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = p.x, y = p.y, z = p.z, w = h }
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Shops.%s.pos'):format(id), val) end)
    if not ok then
        s.pos = vector4(p.x, p.y, p.z, h)
        TriggerClientEvent('bnd_gunshop:client:moved', -1, id, s.pos)
        return notify(src, ('%s 자리를 바꿨어요. (bnd_dev 가 꺼져 있어서 재시작하면 돌아가요)'):format(s.name), 'primary')
    end
    notify(src, ('%s 점원 자리를 저장했어요. 점원은 내가 바라보는 방향을 봐요.'):format(s.name), 'success')
end, 'admin')

AddEventHandler('playerDropped', function() Busy[source] = nil end)
