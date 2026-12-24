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

--------------------------------------------------------------------------------
-- 배달 (휴대폰 사업체 앱 주문 → MDT 수락 → 직원 배달)
--------------------------------------------------------------------------------
local Orders, NextOrder = {}, 1
local function dcfg() return Config.Delivery or {} end
local ACTIVE = { pending = true, accepted = true, delivering = true }

local function pname(P)
    local ci = P and P.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or '시민'
end
local function funds(P) return (P.PlayerData.money.cash or 0) + (P.PlayerData.money.bank or 0) end

local function activeOf(cid)
    for _, o in pairs(Orders) do
        if o.cid == cid and ACTIVE[o.status] then return o end
    end
end

local function notifyCust(o, msg, kind)
    local P = QBCore.Functions.GetPlayerByCitizenId(o.cid)
    if P then notify(P.PlayerData.source, msg, kind or 'primary') end
end

local function viewOf(o)
    local items = {}
    for _, it in ipairs(o.items) do items[#items + 1] = { label = label(it.item), n = it.n, price = it.price } end
    return { id = o.id, ri = o.ri, rest = o.rest, status = o.status, total = o.total, fee = o.fee,
             items = items, who = o.name, courier = o.courierName, at = o.createdAt }
end

-- [손님] 음식점 목록
exports('DeliveryList', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return { ok = false, error = '잠시 뒤에 다시 해 주세요.' } end
    local list = {}
    for ri, r in ipairs(Config.Restaurants or {}) do
        if r.business ~= nil and r.price and not r.npc then
            local info = bizInfo(r.business)
            local d = Data[key(ri)]
            local n = 0
            if info and d and d.menu then
                for item in pairs(d.menu) do if fridgeCount(ri, item) > 0 then n = n + 1 end end
            end
            list[#list + 1] = { ri = ri, label = info and info.label or r.label, open = info ~= nil and n > 0, count = n }
        end
    end
    local mine = activeOf(P.PlayerData.citizenid)
    return { ok = true, list = list, fee = dcfg().Fee or 0, mine = mine and viewOf(mine) or nil }
end)

-- [손님] 메뉴
exports('DeliveryMenu', function(src, ri)
    ri = tonumber(ri)
    local r = ri and place(ri)
    local d = r and Data[key(ri)]
    if not r or r.npc or r.business == nil or not d or not bizInfo(r.business) then
        return { ok = false, error = '지금은 주문할 수 없는 가게예요.' }
    end
    local list = {}
    for item, m in pairs(d.menu or {}) do
        local n = fridgeCount(ri, item)
        if n > 0 then list[#list + 1] = { item = item, label = label(item), price = m.price, stock = math.min(n, dcfg().MaxPerItem or 5) } end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    if #list == 0 then return { ok = false, error = '지금은 주문할 수 있는 음식이 없어요.' } end
    return { ok = true, label = (bizInfo(r.business) or {}).label or r.label, list = list, fee = dcfg().Fee or 0 }
end)

-- [손님] 주문
exports('DeliveryOrder', function(src, ri, items)
    ri = tonumber(ri)
    local P = QBCore.Functions.GetPlayer(src)
    local r = ri and place(ri)
    local d = r and Data[key(ri)]
    if not P or not r or r.npc or r.business == nil or not d or not bizInfo(r.business) then
        return { ok = false, error = '지금은 주문할 수 없는 가게예요.' }
    end
    local cid = P.PlayerData.citizenid
    if activeOf(cid) then return { ok = false, error = '이미 진행 중인 주문이 있어요.' } end
    if type(items) ~= 'table' or #items == 0 then return { ok = false, error = '음식을 골라 주세요.' } end

    local maxEach, maxAll = dcfg().MaxPerItem or 5, dcfg().MaxTotal or 10
    local list, sum, qty, seen = {}, 0, 0, {}
    for _, it in ipairs(items) do
        local item, n = tostring(it.item or ''), math.floor(tonumber(it.n) or 0)
        local m = d.menu and d.menu[item]
        if m and n > 0 and not seen[item] then
            seen[item] = true
            n = math.min(n, maxEach)
            if fridgeCount(ri, item) < n then return { ok = false, error = ('%s 재고가 부족해요.'):format(label(item)) } end
            qty = qty + n
            sum = sum + m.price * n
            list[#list + 1] = { item = item, n = n, price = m.price }
        end
    end
    if #list == 0 then return { ok = false, error = '음식을 골라 주세요.' } end
    if qty > maxAll then return { ok = false, error = ('한 번에 %d개까지 주문할 수 있어요.'):format(maxAll) } end

    local fee = dcfg().Fee or 0
    local total = sum + fee
    if funds(P) < total then return { ok = false, error = ('돈이 모자라요. (%s 필요)'):format(won(total)) } end

    local c = GetEntityCoords(GetPlayerPed(src))
    local id = NextOrder
    NextOrder = NextOrder + 1
    Orders[id] = { id = id, ri = ri, rest = (bizInfo(r.business) or {}).label or r.label, cid = cid, name = pname(P),
                   items = list, sum = sum, fee = fee, total = total,
                   coords = { x = c.x, y = c.y, z = c.z }, status = 'pending', createdAt = os.time() }

    for _, sid in ipairs(GetPlayers()) do
        sid = tonumber(sid)
        if sid and isOwner(sid, ri) then
            notify(sid, ('새 배달 주문이 들어왔어요. (%s) 카운터 → MDT 배달 탭'):format(pname(P)), 'primary')
        end
    end
    return { ok = true, id = id }
end)

-- [손님] 취소
exports('DeliveryCancel', function(src, id)
    local P = QBCore.Functions.GetPlayer(src)
    local o = Orders[tonumber(id) or 0]
    if not P or not o or o.cid ~= P.PlayerData.citizenid then return { ok = false, error = '주문을 찾지 못했어요.' } end
    if o.status ~= 'pending' and o.status ~= 'accepted' then return { ok = false, error = '이미 배달이 시작돼서 취소할 수 없어요.' } end
    o.status = 'cancelled'
    return { ok = true }
end)

-- [직원] 주문 목록 (MDT)
exports('DeliveryOrders', function(bid)
    local ri = restaurantOfBusiness(bid)
    if not ri then return { ok = false, error = '식당 사업체가 아니에요.' } end
    local mine = {}
    for _, o in pairs(Orders) do if o.ri == ri then mine[#mine + 1] = o end end
    table.sort(mine, function(a, b) return a.id > b.id end)
    local list = {}
    for i = 1, math.min(#mine, 30) do list[#list + 1] = viewOf(mine[i]) end
    return { ok = true, list = list }
end)

exports('DeliveryAccept', function(bid, id)
    local ri = restaurantOfBusiness(bid)
    local o = Orders[tonumber(id) or 0]
    if not ri or not o or o.ri ~= ri or o.status ~= 'pending' then return { ok = false, error = '수락할 수 없는 주문이에요.' } end
    for _, it in ipairs(o.items) do
        if fridgeCount(ri, it.item) < it.n then
            return { ok = false, error = ('%s 재고가 부족해요. 냉장고를 채워 주세요.'):format(label(it.item)) }
        end
    end
    o.status = 'accepted'
    notifyCust(o, ('%s이(가) 주문을 수락했어요. 곧 배달해요!'):format(o.rest), 'success')
    return { ok = true }
end)

exports('DeliveryReject', function(bid, id)
    local ri = restaurantOfBusiness(bid)
    local o = Orders[tonumber(id) or 0]
    if not ri or not o or o.ri ~= ri or (o.status ~= 'pending' and o.status ~= 'accepted') then
        return { ok = false, error = '거절할 수 없는 주문이에요.' }
    end
    o.status = 'rejected'
    notifyCust(o, ('%s이(가) 주문을 거절했어요.'):format(o.rest), 'error')
    return { ok = true }
end)

-- [직원] 배달 시작: 냉장고 음식을 배달원 가방으로 옮기고 목적지를 알려줘요
exports('DeliveryStart', function(src, bid, id)
    local ri = restaurantOfBusiness(bid)
    local o = Orders[tonumber(id) or 0]
    local P = QBCore.Functions.GetPlayer(src)
    if not ri or not o or not P or o.ri ~= ri or o.status ~= 'accepted' then
        return { ok = false, error = '배달을 시작할 수 없는 주문이에요.' }
    end
    for _, x in pairs(Orders) do
        if x.status == 'delivering' and x.courierSrc == src then return { ok = false, error = '이미 배달 중인 주문이 있어요.' } end
    end

    local fid = fridgeId(ri)
    exports['qb-inventory']:CreateInventory(fid, fridgeData())
    local moved = {}
    for _, it in ipairs(o.items) do
        for _ = 1, it.n do
            local okR = exports['qb-inventory']:RemoveItem(fid, it.item, 1, false, 'bnd_cook:delivery')
            local okA = okR and exports['qb-inventory']:AddItem(src, it.item, 1, false, nil, 'bnd_cook:delivery')
            if not okA then
                if okR then exports['qb-inventory']:AddItem(fid, it.item, 1, false, nil, 'bnd_cook:delivery-undo') end
                for _, back in ipairs(moved) do
                    exports['qb-inventory']:RemoveItem(src, back, 1, false, 'bnd_cook:delivery-undo')
                    exports['qb-inventory']:AddItem(fid, back, 1, false, nil, 'bnd_cook:delivery-undo')
                end
                return { ok = false, error = '음식을 꺼내지 못했어요. 냉장고 재고와 내 가방 공간을 확인하세요.' }
            end
            moved[#moved + 1] = it.item
        end
    end

    o.status, o.courierSrc, o.courierName = 'delivering', src, pname(P)
    TriggerClientEvent('bnd_cook:client:delivery', src, { id = o.id, x = o.coords.x, y = o.coords.y, z = o.coords.z, who = o.name })
    notifyCust(o, ('%s 배달이 출발했어요. 기다려 주세요!'):format(o.rest), 'success')
    return { ok = true }
end)

-- [배달원] 목적지에서 전달 완료
RegisterNetEvent('bnd_cook:server:deliverDone', function(id)
    local src = source
    local o = Orders[tonumber(id) or 0]
    local C = QBCore.Functions.GetPlayer(src)
    if not o or not C or o.status ~= 'delivering' or o.courierSrc ~= src then return end

    local ped = GetPlayerPed(src)
    local dst = vector3(o.coords.x, o.coords.y, o.coords.z)
    if ped == 0 or #(GetEntityCoords(ped) - dst) > (dcfg().DeliverRange or 4.0) + 3.0 then
        return notify(src, '목적지에서 전달해 주세요.', 'error')
    end

    local cust = QBCore.Functions.GetPlayerByCitizenId(o.cid)
    if not cust then return notify(src, '손님이 접속해 있지 않아요. 음식은 냉장고에 돌려놓으세요.', 'error') end
    local csrc = cust.PlayerData.source

    for _, it in ipairs(o.items) do
        local have = exports['qb-inventory']:GetItemCount(src, it.item) or 0
        if have < it.n then return notify(src, ('가방에 %s이(가) 모자라요.'):format(label(it.item)), 'error') end
        if not exports['qb-inventory']:CanAddItem(csrc, it.item, it.n) then
            notify(csrc, '가방이 꽉 차서 배달을 받을 수 없어요. 자리를 비워 주세요.', 'error')
            return notify(src, '손님 가방이 꽉 찼어요. 잠시 뒤에 다시 시도하세요.', 'error')
        end
    end

    local paid = pay(cust, o.total, 'bnd-cook-delivery')
    if not paid then
        notify(csrc, ('배달 요금 %s이 모자라요.'):format(won(o.total)), 'error')
        return notify(src, '손님이 요금을 낼 수 없어요. 잠시 뒤에 다시 시도하세요.', 'error')
    end

    for _, it in ipairs(o.items) do
        exports['qb-inventory']:RemoveItem(src, it.item, it.n, false, 'bnd_cook:delivery')
        exports['qb-inventory']:AddItem(csrc, it.item, it.n, false, nil, 'bnd_cook:delivery')
        TriggerClientEvent('qb-inventory:client:ItemBox', csrc, QBCore.Shared.Items[it.item], 'add', it.n)
    end

    local d = slot(o.ri)
    if d then d.safe = (d.safe or 0) + o.sum save() end
    if o.fee > 0 then C.Functions.AddMoney('cash', o.fee, 'bnd-cook-delivery-fee') end

    o.status = 'done'
    notify(csrc, ('배달을 받았어요. (%s)'):format(won(o.total)), 'success')
    notify(src, ('배달 완료! 배달비 %s을 받았어요.'):format(won(o.fee)), 'success')
    TriggerClientEvent('bnd_cook:client:deliveryEnd', src)
end)

-- 배달원이 접속을 끊으면 실패 처리, 수락 전 주문은 시간이 지나면 만료
AddEventHandler('playerDropped', function()
    local src = source
    for _, o in pairs(Orders) do
        if o.status == 'delivering' and o.courierSrc == src then
            o.status = 'failed'
            notifyCust(o, '배달이 취소됐어요.', 'error')
        end
    end
end)

CreateThread(function()
    while true do
        Wait(30000)
        local now = os.time()
        for id, o in pairs(Orders) do
            if o.status == 'pending' and now - o.createdAt > (dcfg().ExpireMinutes or 15) * 60 then
                o.status = 'expired'
                notifyCust(o, ('%s 주문이 수락되지 않아 취소됐어요.'):format(o.rest), 'error')
            elseif not ACTIVE[o.status] and now - o.createdAt > 3600 then
                Orders[id] = nil
            end
        end
    end
end)
--------------------------------------------------------------------------------
-- 배달 오토바이 (Faggio): 배달 중인 직원이 지정 자리에서 꺼내요 · 배달이 끝나거나 나가면 지워요
--------------------------------------------------------------------------------
local Bikes = {}   -- [src] = netId
local function bikeCfg() return dcfg().Bike or {} end
local function delivering(src)
    for _, o in pairs(Orders) do if o.status == 'delivering' and o.courierSrc == src then return o end end
end
local function removeBike(src)
    local net = Bikes[src]
    Bikes[src] = nil
    if not net then return end
    local e = NetworkGetEntityFromNetworkId(net)
    if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
end
exports('RemoveDeliveryBike', removeBike)

RegisterNetEvent('bnd_cook:server:deliveryBike', function(i)
    local src = source
    local b = bikeCfg()
    local sp = b.Spawns and b.Spawns[tonumber(i) or 0]
    if not sp then return end
    if not delivering(src) then return notify(src, '배달 중일 때만 배달 오토바이를 꺼낼 수 있어요.', 'error') end
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(sp.x, sp.y, sp.z)) > (b.Range or 3.0) + 3.0 then return end
    if Bikes[src] then
        local e = NetworkGetEntityFromNetworkId(Bikes[src])
        if e and e ~= 0 and DoesEntityExist(e) then return notify(src, '이미 배달 오토바이를 꺼냈어요.', 'error') end
    end
    local veh = CreateVehicleServerSetter(joaat(b.Model or 'faggio'), 'bike', sp.x, sp.y, sp.z, sp.w)
    local t = GetGameTimer() + 3000
    while not DoesEntityExist(veh) and GetGameTimer() < t do Wait(10) end
    if not DoesEntityExist(veh) then return notify(src, '오토바이를 꺼내지 못했어요.', 'error') end
    local plate = ('DELV%04d'):format(math.random(0, 9999))
    SetVehicleNumberPlateText(veh, plate)
    Bikes[src] = NetworkGetNetworkIdFromEntity(veh)
    if GetResourceState('qb-vehiclekeys') == 'started' then pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, plate) end) end
    TriggerClientEvent('bnd_cook:client:deliveryBike', src, Bikes[src], plate)
end)

-- 배달이 끝나면 (전달 · 실패 · 만료) 오토바이도 정리
AddEventHandler('playerDropped', function() removeBike(source) end)
CreateThread(function()
    while true do
        Wait(10000)
        for src in pairs(Bikes) do if not delivering(src) then removeBike(src) end end
    end
end)
