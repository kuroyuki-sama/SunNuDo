-- 차량 부품 상점 (서버): 직원 자리 · 부품 사기 · 폐타이어 팔기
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

-- 가방에서 큰 부품 사용: 손에 들기 · 넣기
for _, item in ipairs({ T.OldItem, T.NewItem, T.UsedItem, Config.Engine.HoldItem, Config.Door.Item or nil }) do
    QBCore.Functions.CreateUseableItem(item, function(src) TriggerClientEvent('bnd_salvage:client:holdTire', src, item) end)
end

--------------------------------------------------------------------------------
-- 직원 자리 (shops.json · 관리자가 정한 곳에만)
--------------------------------------------------------------------------------
local RES = GetCurrentResourceName()
local Shops, Loaded = {}, false   -- { id, x, y, z, h }
local OLD = { { -362.0, -132.5 }, { -1140.5, -1993.0 }, { 1183.0, 2651.0 } }   -- 예전 기본 자리 (추정값이라 없앴어요)
local function syncShops(to) TriggerClientEvent('bnd_salvage:client:shops', to or -1, Shops) end
local function saveShops() SaveResourceFile(RES, 'shops.json', json.encode(Shops, { indent = true }), -1) end
local function addShop(x, y, z, h)
    local m = 0
    for _, s in ipairs(Shops) do m = math.max(m, s.id) end
    Shops[#Shops + 1] = { id = m + 1, x = x, y = y, z = z, h = h }
end
function BndLoadShops()
    local raw = LoadResourceFile(RES, 'shops.json')
    local ok, t = pcall(function() return raw and json.decode(raw) end)
    if ok and type(t) == 'table' then Shops = t
    else   -- 처음 한 번: /partspoint 로 옮겨 둔 자리만 가져와요
        for i, s in ipairs(Config.PartsShops or {}) do
            local o = OLD[i]
            if o and math.abs(s.pos.x - o[1]) + math.abs(s.pos.y - o[2]) > 0.5 then addShop(s.pos.x, s.pos.y, s.pos.z, s.pos.w) end
        end
        if #Shops > 0 then saveShops() end
    end
    Loaded = true
    syncShops()
end
CreateThread(function() Wait(3000) BndLoadShops() end)   -- F9 설정이 먼저 들어오게
RegisterNetEvent('bnd_salvage:server:shops', function() if Loaded then syncShops(source) end end)

local function nearShop(src, max)
    local c, best, bd = GetEntityCoords(GetPlayerPed(src)), nil, max
    for i, s in ipairs(Shops) do
        local d = #(c - vector3(s.x, s.y, s.z))
        if d <= bd then best, bd = i, d end
    end
    return best
end
local function addHere(src)
    if not Loaded then return end
    if nearShop(src, 3.0) then return notify(src, '3m 안에 이미 부품 상점이 있어요. 옮기려면 먼저 /부품상점삭제 를 해 주세요.', 'error') end
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    addShop(c.x, c.y, c.z, GetEntityHeading(ped))
    saveShops()
    syncShops()
    notify(src, ('부품 상점 직원을 세웠어요. (모두 %d곳) 직원은 내가 바라보는 방향을 봐요.'):format(#Shops), 'success')
end
QBCore.Commands.Add('부품상점추가', '지금 서 있는 자리에 차량 부품 상점 직원 세우기 (관리자)', {}, false, addHere, 'admin')
QBCore.Commands.Add('partspoint', '/부품상점추가 와 같아요 (관리자)', {}, false, addHere, 'admin')
QBCore.Commands.Add('부품상점삭제', '가장 가까운 차량 부품 상점 지우기 (관리자, 10m 안)', {}, false, function(src)
    local i = nearShop(src, 10.0)
    if not i then return notify(src, '10m 안에 부품 상점이 없어요.', 'error') end
    table.remove(Shops, i)
    saveShops()
    syncShops()
    notify(src, ('부품 상점을 지웠어요. (남은 곳 %d곳)'):format(#Shops), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 사고팔기 (상점 팝업창에서)
--------------------------------------------------------------------------------
local function status(src, P, res)
    res.have = { [T.OldItem] = BndTireCount(src, T.OldItem), [T.UsedItem] = BndTireCount(src, T.UsedItem) }
    for _, c in ipairs(BndCatalog()) do res.have[c.item] = BndTireCount(src, c.item) end
    res.cash, res.bank = P.PlayerData.money.cash or 0, P.PlayerData.money.bank or 0
    return res
end

-- 장바구니 확인: 파는 물건인지 · 개수 제한 · 무게 · 빈칸 → 합계
local function checkCart(src, cart)
    local cat, want, total, weight, kinds, tires = {}, {}, 0, 0, 0, 0
    for _, c in ipairs(BndCatalog()) do cat[c.item] = c end
    if type(cart) ~= 'table' then return nil, '장바구니가 비어 있어요.' end
    for _, l in ipairs(cart) do
        local c, n = type(l) == 'table' and cat[l.item], type(l) == 'table' and math.floor(tonumber(l.n) or 0) or 0
        if not c or n < 1 or n > 20 or want[l.item] then return nil, '살 수 없는 물건이 있어요.' end
        local label = (QBCore.Shared.Items[l.item] or {}).label or l.item
        if c.tire then tires = tires + n elseif BndTireCount(src, l.item) + n > c.max then return nil, ('%s: %d개까지만 들 수 있어요.'):format(label, c.max) end
        want[l.item] = n
        kinds, total, weight = kinds + 1, total + c.price * n, weight + ((QBCore.Shared.Items[l.item] or {}).weight or 0) * n
    end
    if kinds == 0 then return nil, '장바구니가 비어 있어요.' end
    if tires > 0 and BndTireCount(src, T.OldItem) + BndTireCount(src, T.NewItem) + BndTireCount(src, T.UsedItem) + tires > T.MaxTires then
        return nil, ('타이어는 폐타이어까지 합쳐 %d개만 들 수 있어요.'):format(T.MaxTires)
    end
    if (exports['qb-inventory']:GetFreeWeight(src) or 0) < weight then return nil, '가방이 너무 무거워요. 짐을 줄이고 다시 와 주세요.' end
    local _, free = exports['qb-inventory']:GetSlots(src)
    if (free or 0) < kinds then return nil, ('가방에 빈칸이 %d개 있어야 해요.'):format(kinds) end
    return want, total
end

local Busy = {}
local function shop(src, act, data)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return { ok = false } end
    if not nearShop(src, 6.0) then return { ok = false, msg = '부품 상점 직원 옆에서 해 주세요.' } end
    if act == 'info' then return status(src, P, { ok = true }) end
    if act == 'sell' then
        if BndTireCount(src, T.OldItem) < 1 or not BndTireTake(src, T.OldItem) then return status(src, P, { ok = false, msg = '팔 폐타이어가 없어요.' }) end
        P.Functions.AddMoney('cash', T.SellPrice, 'bnd-parts-sell')
        return status(src, P, { ok = true, msg = ('폐타이어를 %s에 팔았어요.'):format(won(T.SellPrice)) })
    elseif act == 'buy' then
        local want, total = checkCart(src, data)
        if not want then return status(src, P, { ok = false, msg = total }) end
        local m = P.PlayerData.money
        local pay = (m.cash or 0) >= total and 'cash' or (m.bank or 0) >= total and 'bank' or nil
        if not pay or not P.Functions.RemoveMoney(pay, total, 'bnd-parts-buy') then return status(src, P, { ok = false, msg = ('돈이 모자라요. (%s 필요)'):format(won(total)) }) end
        local back = 0
        for _, c in ipairs(BndCatalog()) do
            for _ = 1, want[c.item] or 0 do if not BndTireGive(src, c.item) then back = back + c.price end end
        end
        if back > 0 then
            P.Functions.AddMoney(pay, back, 'bnd-parts-refund')
            return status(src, P, { ok = back < total, msg = ('가방에 못 넣은 물건 값 %s을 돌려드렸어요.'):format(won(back)) })
        end
        return status(src, P, { ok = true, msg = ('%s을 %s로 결제했어요.'):format(won(total), pay == 'cash' and '현금으' or '은행으') })
    end
    return { ok = false }
end
QBCore.Functions.CreateCallback('bnd_salvage:server:shop', function(src, cb, act, data)
    if Busy[src] then return cb({ ok = false, msg = '잠깐만 기다려 주세요.' }) end
    Busy[src] = true
    local ok, res = pcall(shop, src, act, data)
    Busy[src] = nil
    if not ok then print('^1[bnd_salvage] ' .. tostring(res) .. '^7') res = { ok = false, msg = '오류가 났어요.' } end
    cb(res)
end)
