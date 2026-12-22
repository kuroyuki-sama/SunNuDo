-- 선누도 식당 사기 (서버): 주인 · 진열한 음식 · 금고
--   저장: 서버 KVP 'restaurants' (카지노 주인 · 금고와 같은 방식)
--   돈 · 아이템 · 거리 · 주인은 모두 서버가 확인해요
local QBCore = exports['qb-core']:GetCoreObject()

local Data = {}   -- ['식당번호'] = { owner = cid, ownerName, paid, safe, stock = { [아이템] = { count, price } } }
do
    local ok, t = pcall(json.decode, GetResourceKvpString('restaurants') or '{}')
    if ok and type(t) == 'table' then Data = t end
end
local function save() SetResourceKvp('restaurants', json.encode(Data)) end

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function nameOf(P) local ci = P and P.PlayerData.charinfo or {} local n = (ci.lastname or '') .. (ci.firstname or '') return n ~= '' and n or '시민' end
local function label(item) local it = QBCore.Shared.Items and QBCore.Shared.Items[item] return it and it.label or item end
local function key(ri) return tostring(math.floor(tonumber(ri) or 0)) end

local function place(ri)
    local r = Config.Restaurants[tonumber(ri) or 0]
    if r and r.price and r.counter then return r end
end

local function atCounter(src, r)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local c = r.counter
    return #(GetEntityCoords(ped) - vector3(c.x, c.y, c.z)) <= Config.CounterDistance + 1.5
end

local function atKiosk(src, r)
    local k = r.kiosk
    if not k then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vector3(k.x, k.y, k.z)) <= (Config.FacilityDistance or 1.8) + 1.5
end

-- 사업체 식당 (Config.Restaurants[i].business = 사업장 id)
local function bizId(ri) local r = Config.Restaurants[tonumber(ri) or 0] return r and r.business end
local function bizInfo(id)
    if not id or GetResourceState('bnd_group') ~= 'started' then return nil end
    local ok, i = pcall(function() return exports.bnd_group:BusinessInfo(id) end)
    return ok and i or nil
end
local function bizMember(src, id)
    local P = QBCore.Functions.GetPlayer(src)
    local b = P and P.PlayerData.metadata and P.PlayerData.metadata.business
    return b ~= nil and tostring(b) == tostring(id) and bizInfo(id) ~= nil
end
local function slot(ri)   -- 진열 · 금고 칸 (사업체 식당은 처음 쓸 때 만들어요)
    local k = key(ri)
    if not Data[k] and bizId(ri) then Data[k] = { safe = 0, stock = {} } end
    return Data[k]
end

local function isOwner(src, ri)
    if bizId(ri) then return bizMember(src, bizId(ri)) end
    local d, P = Data[key(ri)], QBCore.Functions.GetPlayer(src)
    return d ~= nil and P ~= nil and d.owner == P.PlayerData.citizenid
end
function RestaurantCanCook(src, ri) return isOwner(src, ri) end   -- server.lua 요리 자리 확인에서 써요

-- 진열할 수 있는 음식: 식당 레시피의 결과 아이템
local function sellable()
    local set = {}
    for _, c in ipairs(Config.Combos or {}) do
        if c.result and c.result.item then set[c.result.item] = c.label or true end
    end
    return set
end

local function count(src, item)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, item) end)
    return ok and tonumber(n) or 0
end

local function pay(P, amount, why)
    if amount <= 0 then return true end
    local m = P.PlayerData.money
    local t = (m.cash or 0) >= amount and 'cash' or (m.bank or 0) >= amount and 'bank' or nil
    return t ~= nil and P.Functions.RemoveMoney(t, amount, why) and t   -- 낸 돈 종류 (돌려줄 때)
end

local function fridgeId(ri) return ('bnd_fridge_%d'):format(tonumber(ri) or 0) end
local function fridgeData()
    local f = Config.Fridge or {}
    return { label = '냉장고', maxweight = f.maxweight or 2000000, slots = f.slots or 64 }
end
local function fridgeCount(ri, item)
    local id = fridgeId(ri)
    exports['qb-inventory']:CreateInventory(id, fridgeData())
    local inv = exports['qb-inventory']:GetInventory(id)
    local n = 0
    for _, it in pairs(inv and inv.items or {}) do
        if it.name == item then n = n + (it.amount or 0) end
    end
    return n
end

-- 카운터 · 키오스크 화면 정보 (메뉴에 등록된 요리 + 냉장고 재고)
QBCore.Functions.CreateCallback('bnd_cook:server:counter', function(src, cb, ri)
    local r = place(ri)
    if not r or not (atCounter(src, r) or atKiosk(src, r)) then return cb(nil) end
    local d = Data[key(ri)]
    local out = { label = r.label, price = r.price, owned = d ~= nil, mine = isOwner(src, ri), ownerName = d and d.ownerName, stock = {} }
    if bizId(ri) then
        local info = bizInfo(bizId(ri))
        out.business = true
        out.owned = info ~= nil
        out.ownerName = info and info.label or nil
        out.label = info and info.label or r.label
    end
    for item, m in pairs(d and d.menu or {}) do
        local n = fridgeCount(ri, item)
        if n > 0 then out.stock[#out.stock + 1] = { item = item, label = label(item), count = n, price = m.price } end
    end
    table.sort(out.stock, function(a, b) return a.label < b.label end)
    if out.mine then
        out.safe = d and d.safe or 0
        out.sellBack = math.floor(((d and d.paid) or r.price) * Config.SellBackRate)
        out.have = {}
    end
    cb(out)
end)

-- 식당 사기 (현금 → 모자라면 은행)
RegisterNetEvent('bnd_cook:server:buyPlace', function(ri)
    local src = source
    local r, P = place(ri), QBCore.Functions.GetPlayer(src)
    if not r or not P or not atCounter(src, r) then return end
    if bizId(ri) then return notify(src, '이 가게는 가게 앞 관리인에게 사업장으로 인수해요.', 'error') end
    if Data[key(ri)] then return notify(src, '이미 주인이 있는 식당이에요.', 'error') end
    if not pay(P, r.price, 'bnd-cook-buy-restaurant') then return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(r.price)), 'error') end
    Data[key(ri)] = { owner = P.PlayerData.citizenid, ownerName = nameOf(P), paid = r.price, safe = 0, stock = {} }
    save()
    notify(src, ('%s의 주인이 됐어요! 주방에서 요리하고 카운터에 진열해 보세요.'):format(r.label), 'success')
    print(('[bnd_cook] %s(%s) 가 %s 를 %s 에 샀어요'):format(GetPlayerName(src) or src, P.PlayerData.citizenid, r.label, won(r.price)))
end)

-- 식당 팔기: 진열한 음식을 먼저 빼야 해요 → 산 값 × SellBackRate + 금고
RegisterNetEvent('bnd_cook:server:sellPlace', function(ri)
    local src = source
    local r, P = place(ri), QBCore.Functions.GetPlayer(src)
    if not r or not P or not atCounter(src, r) or not isOwner(src, ri) then return end
    if bizId(ri) then return notify(src, '사업체 가게는 휴대폰 [사업체] 앱에서 폐업해요.', 'error') end
    local d = Data[key(ri)]
    for _, s in pairs(d.stock or {}) do if s.count > 0 then return notify(src, '진열한 음식을 먼저 빼 주세요.', 'error') end end
    local money = math.floor((d.paid or r.price) * Config.SellBackRate) + (d.safe or 0)
    Data[key(ri)] = nil
    save()
    P.Functions.AddMoney('bank', money, 'bnd-cook-sell-restaurant')
    notify(src, ('%s을(를) 팔았어요. %s이 은행으로 들어왔어요. (금고 돈 포함)'):format(r.label, won(money)), 'success')
end)

-- 금고 받기
RegisterNetEvent('bnd_cook:server:collect', function(ri)
    local src = source
    local r, P = place(ri), QBCore.Functions.GetPlayer(src)
    if not r or not P or not atCounter(src, r) or not isOwner(src, ri) then return end
    local d = slot(ri)
    local money = d and d.safe or 0
    if money <= 0 then return notify(src, '금고가 비어 있어요.', 'error') end
    local accOk, accOn = pcall(function() return exports.bnd_group:AccountEnabled() end)
    if bizId(ri) and not (accOk and accOn) then
        -- 공용 계좌가 꺼져 있으면: 사장 · 관리자 권한 직급만 금고를 받아요 (내 계좌로)
        local okP, can = pcall(function() return exports.bnd_group:BusinessPerm(src, 'admin') end)
        if not okP or not can then return notify(src, '가게 금고는 사장이나 관리자 권한 직급만 받을 수 있어요.', 'error') end
        d.safe = 0
        save()
        P.Functions.AddMoney('bank', money, 'bnd-business-sales')
        return notify(src, ('금고에서 %s을 받았어요. (은행)'):format(won(money)), 'success')
    end
    if bizId(ri) then
        -- 사업체 가게: 금고 → 사업체 공용 계좌
        d.safe = 0
        save()
        exports.bnd_group:BusinessDeposit(bizId(ri), money, nameOf(P), '가게 매출 (카운터 금고)')
        return notify(src, ('금고 %s을 사업체 공용 계좌로 옮겼어요.'):format(won(money)), 'success')
    end
    d.safe = 0
    save()
    P.Functions.AddMoney('bank', money, 'bnd-cook-safe')
    notify(src, ('금고에서 %s을 받았어요. (은행)'):format(won(money)), 'success')
end)

-- 진열하기: 내 가방 → 카운터 (값은 새로 정한 값으로)
RegisterNetEvent('bnd_cook:server:stock', function(ri, item, n, price)
    local src = source
    local r = place(ri)
    if not r or not atCounter(src, r) or not isOwner(src, ri) then return end
    item, n, price = tostring(item or ''), math.floor(tonumber(n) or 0), math.floor(tonumber(price) or -1)
    if not sellable()[item] then return notify(src, '이 식당에서 만든 음식만 진열할 수 있어요.', 'error') end
    if price < 0 or price > Config.MaxFoodPrice then return notify(src, ('값은 0~%s 사이로 정해 주세요.'):format(won(Config.MaxFoodPrice)), 'error') end
    local d = slot(ri)
    d.stock = d.stock or {}
    local s = d.stock[item] or { count = 0, price = price }
    if n < 1 or s.count + n > Config.MaxStock then return notify(src, ('한 음식은 %d개까지 진열할 수 있어요.'):format(Config.MaxStock), 'error') end
    if count(src, item) < n or not exports['qb-inventory']:RemoveItem(src, item, n, false, 'bnd_cook:stock') then return notify(src, '가방에 그만큼 없어요.', 'error') end
    s.count, s.price = s.count + n, price
    d.stock[item] = s
    save()
    notify(src, ('%s %d개를 %s에 진열했어요. (모두 %d개)'):format(label(item), n, won(price), s.count), 'success')
end)

-- 진열 빼기: 카운터 → 내 가방 (가방이 차면 그대로 둬요)
RegisterNetEvent('bnd_cook:server:unstock', function(ri, item)
    local src = source
    local r = place(ri)
    if not r or not atCounter(src, r) or not isOwner(src, ri) then return end
    local d = Data[key(ri)]
    local s = d and d.stock and d.stock[tostring(item or '')]
    if not s or s.count < 1 then return end
    if not exports['qb-inventory']:AddItem(src, item, s.count, false, nil, 'bnd_cook:unstock') then return notify(src, '가방이 꽉 찼어요.', 'error') end
    notify(src, ('%s %d개를 뺐어요.'):format(label(item), s.count), 'success')
    d.stock[item] = nil
    save()
end)

-- 손님: 음식 1개 사기 (현금 → 모자라면 은행) → 돈은 금고
RegisterNetEvent('bnd_cook:server:buyFood', function(ri, item)
    local src = source
    local r, P = place(ri), QBCore.Functions.GetPlayer(src)
    if not r or not P or not (atCounter(src, r) or atKiosk(src, r)) then return end
    local d = Data[key(ri)]
    item = tostring(item or '')
    local m = d and d.menu and d.menu[item]
    if not m then return notify(src, '메뉴에 없는 음식이에요.', 'error') end
    local fid = fridgeId(ri)
    if fridgeCount(ri, item) < 1 then return notify(src, '다 팔렸어요.', 'error') end

    local paid = pay(P, m.price, 'bnd-cook-food')
    if not paid then return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(m.price)), 'error') end

    if not exports['qb-inventory']:RemoveItem(fid, item, 1, false, 'bnd_cook:sell') then
        if m.price > 0 then P.Functions.AddMoney(paid, m.price, 'bnd-cook-food-refund') end
        return notify(src, '다 팔렸어요.', 'error')
    end
    if not exports['qb-inventory']:AddItem(src, item, 1, false, nil, 'bnd_cook:buy') then
        exports['qb-inventory']:AddItem(fid, item, 1, false, nil, 'bnd_cook:sell-refund')
        if m.price > 0 then P.Functions.AddMoney(paid, m.price, 'bnd-cook-food-refund') end
        return notify(src, '가방이 꽉 차서 못 샀어요. 돈은 돌려드렸어요.', 'error')
    end
    d.safe = (d.safe or 0) + m.price
    save()
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add', 1)
    notify(src, ('%s을(를) %s에 샀어요.'):format(label(item), won(m.price)), 'success')
end)

-- NPC 식당: 메뉴에서 1개 사기 (현금 → 모자라면 은행) · 값은 config 가 정해요
RegisterNetEvent('bnd_cook:server:buyNpc', function(ri, i)
    local src = source
    local r, P = Config.Restaurants[tonumber(ri) or 0], QBCore.Functions.GetPlayer(src)
    local m = r and r.npc and r.npc.menu and r.npc.menu[tonumber(i) or 0]
    if not m or not P or not r.counter or not atCounter(src, r) then return end
    local def = QBCore.Shared.Items[m.item]
    if not def then return notify(src, '지금은 팔지 않는 메뉴예요.', 'error') end
    local paid = pay(P, m.price, 'bnd-cook-npc')
    if not paid then return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(m.price)), 'error') end
    if not exports['qb-inventory']:AddItem(src, m.item, 1, false, nil, 'bnd_cook:npc') then
        if m.price > 0 then P.Functions.AddMoney(paid, m.price, 'bnd-cook-npc-refund') end
        return notify(src, '가방이 꽉 차서 못 샀어요. 돈은 돌려드렸어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, def, 'add', 1)
    notify(src, ('%s을(를) %s에 샀어요.'):format(def.label, won(m.price)), 'success')
end)

exports('GetRestaurantOwner', function(ri) local d = Data[key(ri)] return d and d.owner, d and d.ownerName end)
-- 예전 방식(카운터에서 산) 주인을 떼어내요 → bnd_business 가 그 사람에게 사업체를 만들어 줘요 (진열 · 금고는 그대로)
exports('TakeLegacyOwner', function(ri)
    local d = Data[key(ri)]
    if not d or not d.owner then return nil end
    local cid, name = d.owner, d.ownerName
    d.owner, d.ownerName, d.paid = nil, nil, nil
    save()
    return cid, name
end)

-- 자리 옮기기 (관리자 명령어 · bnd_business 사장 명령어가 같이 써요)
local function setCounter(ri, v)
    local r = Config.Restaurants[ri]
    if not r then return false end
    if GetResourceState('bnd_dev') == 'started' then
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Restaurants.%d.counter'):format(ri), v)
    else
        r.counter = vector4(v.x, v.y, v.z, v.w)
        TriggerClientEvent('bnd_cook:client:counter', -1, ri, r.counter)
    end
    return true
end
exports('SetCounter', setCounter)
exports('SetStation', function(ri, si, v)
    local r = Config.Restaurants[ri]
    if not r or r.npc or not si or si < 1 or si > #(r.stations or {}) + 1 then return false end
    if GetResourceState('bnd_dev') == 'started' then
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Restaurants.%d.stations.%d'):format(ri, si), v)
    else
        r.stations[si] = vector4(v.x, v.y, v.z, v.w)
        TriggerClientEvent('bnd_cook:client:stations', -1, ri, r.stations)
    end
    return true
end)
exports('Restaurant', function(ri) local r = Config.Restaurants[ri] return r and { counter = r.counter, stations = r.stations, label = r.label } end)

-- 관리자: 주인 없애기  /restaurantowner 번호 off   (진열한 음식 · 금고도 같이 사라져요)
QBCore.Commands.Add('restaurantowner', '식당 주인 보기 · 없애기 (관리자)', { { name = '식당', help = '번호' }, { name = 'off', help = 'off 면 주인 없애기' } }, true, function(src, args)
    local ri = tonumber(args[1])
    local r = place(ri)
    if not r then return notify(src, '살 수 있는 식당 번호를 써 주세요.', 'error') end
    local d = Data[key(ri)]
    if args[2] ~= 'off' then return notify(src, ('%s 주인: %s · 금고 %s'):format(r.label, d and d.ownerName or '없음', won(d and d.safe or 0)), 'primary') end
    Data[key(ri)] = nil
    save()
    notify(src, ('%s 주인을 없앴어요.'):format(r.label), 'success')
end, 'admin')

-- 관리자: 카운터 자리  /cookcounter 식당번호
QBCore.Commands.Add('cookcounter', '식당 카운터를 지금 자리로 (관리자)', { { name = '식당', help = '번호' } }, true, function(src, args)
    local ri = tonumber(args[1])
    local r = ri and Config.Restaurants[ri]
    if not r then return notify(src, '/cookcounter 식당번호', 'error') end
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    local v = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
    setCounter(ri, v)
    notify(src, ('%s 카운터를 옮겼어요.'):format(r.label), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 시설 위치 (냉장고 · 키오스크) + 냉장고 열기
--------------------------------------------------------------------------------
local function setFacility(ri, kind, v)
    local r = Config.Restaurants[ri]
    if not r then return false end
    if GetResourceState('bnd_dev') == 'started' then
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Restaurants.%d.%s'):format(ri, kind), v)
    else
        r[kind] = vector4(v.x, v.y, v.z, v.w)
        TriggerClientEvent('bnd_cook:client:facility', -1, ri, kind, r[kind])
    end
    return true
end

local function facilityCommand(name, kind, ko)
    QBCore.Commands.Add(name, ('식당 %s 자리를 지금 자리로 (관리자)'):format(ko), { { name = '식당', help = '번호' } }, true, function(src, args)
        local ri = tonumber(args[1])
        local r = ri and Config.Restaurants[ri]
        if not r or r.npc or not r.price then return notify(src, ('/%s 식당번호 (NPC 식당은 안 돼요)'):format(name), 'error') end
        local ped = GetPlayerPed(src)
        local c = GetEntityCoords(ped)
        setFacility(ri, kind, { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) })
        notify(src, ('%s %s 자리를 옮겼어요.'):format(r.label, ko), 'success')
    end, 'admin')
end
facilityCommand('cookfridge', 'fridge', '냉장고')
facilityCommand('cookkiosk', 'kiosk', '키오스크')

RegisterNetEvent('bnd_cook:server:openFridge', function(ri)
    local src = source
    ri = tonumber(ri)
    local r = ri and Config.Restaurants[ri]
    if not r or r.npc or not r.price or not r.fridge then return end
    local ped, f = GetPlayerPed(src), r.fridge
    if ped == 0 or #(GetEntityCoords(ped) - vector3(f.x, f.y, f.z)) > (Config.FacilityDistance or 1.8) + 1.5 then return end
    if not isOwner(src, ri) then return notify(src, '이 가게 직원만 냉장고를 쓸 수 있어요.', 'error') end

    local id = ('bnd_fridge_%d'):format(ri)
    local data = { label = '냉장고', maxweight = (Config.Fridge or {}).maxweight or 2000000, slots = (Config.Fridge or {}).slots or 64 }
    exports['qb-inventory']:CreateInventory(id, data)
    exports['qb-inventory']:OpenInventory(src, id, data)
end)

--------------------------------------------------------------------------------
-- MDT 요리 탭 (bnd_group 이 권한을 확인한 뒤 불러요)
--------------------------------------------------------------------------------
local function restaurantOfBusiness(bid)
    for i, r in ipairs(Config.Restaurants or {}) do
        if r.business ~= nil and tostring(r.business) == tostring(bid) then return i end
    end
end
exports('CookRestaurantOf', restaurantOfBusiness)

exports('CookMenu', function(bid)
    local ri = restaurantOfBusiness(bid)
    if not ri then return nil end
    local d = slot(ri)
    if not d then return nil end
    local list, seen = {}, {}
    for _, c in ipairs(Config.Combos or {}) do
        local it = c.result and c.result.item
        if it and not seen[it] then
            seen[it] = true
            local m = d.menu and d.menu[it]
            list[#list + 1] = { item = it, label = c.label or label(it), on = m ~= nil, price = m and m.price or 0, stock = fridgeCount(ri, it) }
        end
    end
    return { safe = d.safe or 0, max = Config.MenuPriceMax or 500000, list = list }
end)

exports('CookSetMenu', function(bid, item, on, price)
    local ri = restaurantOfBusiness(bid)
    if not ri then return { ok = false, error = '식당 사업체가 아니에요.' } end
    if not sellable()[item] then return { ok = false, error = '등록할 수 없는 요리예요.' } end
    local d = slot(ri)
    if not d then return { ok = false, error = '가게 정보를 찾지 못했어요.' } end
    d.menu = d.menu or {}
    if on then
        price = math.floor(tonumber(price) or -1)
        local max = Config.MenuPriceMax or 500000
        if price < 0 or price > max then return { ok = false, error = ('가격은 0원부터 %d원까지예요.'):format(max) } end
        d.menu[item] = { price = price }
    else
        d.menu[item] = nil
    end
    save()
    return { ok = true }
end)

exports('CookCollect', function(src, bid)
    local ri = restaurantOfBusiness(bid)
    local P = QBCore.Functions.GetPlayer(src)
    if not ri or not P then return { ok = false, error = '식당 사업체가 아니에요.' } end
    local d = slot(ri)
    local money = d and d.safe or 0
    if money <= 0 then return { ok = false, error = '금고가 비어 있어요.' } end
    d.safe = 0
    save()
    exports.bnd_group:BusinessDeposit(bid, money, nameOf(P), '가게 매출 (MDT 금고)')
    return { ok = true, amount = money }
end)