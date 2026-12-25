-- 1:1 거래: 두 사람이 서로 내놓을 것(아이템 · 현금 · 은행 이체 · 차)을 고르고, 둘 다 잠금 → 확정 → 카운트다운 → 서버가 다시 확인하고 한꺼번에 바꿔요
--   바꾸기 전까지는 아무것도 빼지 않아요 (복사 방지) · 고치면 둘 다 잠금이 풀려요 (사기 방지) · 값(가격)은 어디에도 안 보여 줘요
local QBCore = exports['qb-core']:GetCoreObject()
local Inv = exports['qb-inventory']

local Trades, In, Invites = {}, {}, {}   -- Trades[id] · In[src] = id · Invites[대상] = { from, at }
local nextId = 0

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end
local function P(src) return QBCore.Functions.GetPlayer(src) end
local function nameOf(src)
    local p = P(src)
    local ci = p and p.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or ('시민 ' .. tostring(src))
end
local function dist(a, b) return #(GetEntityCoords(GetPlayerPed(a)) - GetEntityCoords(GetPlayerPed(b))) end
local function trim(p) return (tostring(p or ''):gsub('^%s+', ''):gsub('%s+$', '')) end
local function other(t, src) return t.a == src and t.b or t.a end
local function blocked(it) return not it or Config.Blocked[it.name] or (type(it.info) == 'table' and it.info.bnd_duty) end

local function emptyOffer() return { items = {}, cash = 0, bank = 0, car = nil } end

-- 화면에 보낼 것 (값 · 가격 없음)
local function offerView(o)
    local items = {}
    for slot, e in pairs(o.items) do
        local def = QBCore.Shared.Items[e.name] or {}
        items[#items + 1] = { slot = slot, name = e.name, label = def.label or e.name, image = def.image, amount = e.amount }
    end
    table.sort(items, function(x, y) return x.slot < y.slot end)
    return { items = items, cash = o.cash, bank = o.bank, car = o.car and { plate = o.car.plate, label = o.car.label } or nil }
end

local function push(t)
    for _, src in ipairs({ t.a, t.b }) do
        local o = other(t, src)
        TriggerClientEvent('bnd_trade:client:state', src, {
            otherName = nameOf(o), countdown = t.countdown,
            me = { offer = offerView(t.offer[src]), locked = t.lock[src] == true, confirmed = t.ok[src] == true },
            them = { offer = offerView(t.offer[o]), locked = t.lock[o] == true, confirmed = t.ok[o] == true },
        })
    end
end

local function changed(t)   -- 무엇이든 바뀌면 둘 다 잠금 · 확정 풀림
    t.lock, t.ok, t.countdown = {}, {}, nil
    t.ver = t.ver + 1
end

local function close(id, why, quiet)
    local t = Trades[id]
    if not t then return end
    Trades[id] = nil
    for _, src in ipairs({ t.a, t.b }) do
        In[src] = nil
        TriggerClientEvent('bnd_trade:client:close', src)
        if why and not quiet then notify(src, why, 'error') end
    end
end

--------------------------------------------------------------------------------
-- 요청 · 수락
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_trade:server:request', function(target)
    local src = source
    target = tonumber(target)
    if not target or target == src or not P(src) or not P(target) then return notify(src, '거래할 사람을 찾지 못했어요.', 'error') end
    if In[src] or In[target] then return notify(src, '이미 거래 중이에요.', 'error') end
    if dist(src, target) > Config.RequestRange + 1.0 then return notify(src, '더 가까이 가서 요청해 주세요.', 'error') end
    Invites[target] = { from = src, at = os.time() }
    TriggerClientEvent('bnd_trade:client:invite', target, nameOf(src), Config.InviteSeconds)
    notify(src, ('%s 님에게 거래를 요청했어요.'):format(nameOf(target)))
end)

RegisterNetEvent('bnd_trade:server:answer', function(yes)
    local src = source
    local inv = Invites[src]
    Invites[src] = nil
    if not inv then return end
    local from = inv.from
    if not yes then return notify(from, ('%s 님이 거래를 거절했어요.'):format(nameOf(src)), 'error') end
    if os.time() - inv.at > Config.InviteSeconds then return notify(src, '요청 시간이 지났어요.', 'error') end
    if not P(from) or In[from] or In[src] then return notify(src, '거래할 수 없어요.', 'error') end
    if dist(src, from) > Config.KeepRange then return notify(src, '너무 멀어요.', 'error') end
    nextId = nextId + 1
    local t = { id = nextId, a = from, b = src, offer = { [from] = emptyOffer(), [src] = emptyOffer() }, lock = {}, ok = {}, ver = 0 }
    Trades[t.id], In[from], In[src] = t, t.id, t.id
    TriggerClientEvent('bnd_trade:client:open', from)
    TriggerClientEvent('bnd_trade:client:open', src)
    push(t)
end)

--------------------------------------------------------------------------------
-- 내놓을 것 고르기
--------------------------------------------------------------------------------
local function ownedCar(src, plate)
    local p = P(src)
    return p and MySQL.single.await('SELECT plate, vehicle, state, depotprice FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { trim(plate), p.PlayerData.citizenid })
end

local function carLabel(model)
    local v = QBCore.Shared.Vehicles and QBCore.Shared.Vehicles[model] or {}
    return ((v.brand or '') .. ' ' .. (v.name or model)):gsub('^ ', '')
end

-- 내 가방 (거래할 수 있는 것만) · 내 차
QBCore.Functions.CreateCallback('bnd_trade:server:mine', function(src, cb)
    local p = P(src)
    if not p then return cb({ items = {}, cars = {} }) end
    local items = {}
    for slot, it in pairs(p.PlayerData.items or {}) do
        if it and not blocked(it) then
            local def = QBCore.Shared.Items[it.name] or {}
            items[#items + 1] = { slot = tonumber(slot) or it.slot, name = it.name, label = def.label or it.name, image = def.image, amount = it.amount }
        end
    end
    table.sort(items, function(x, y) return x.slot < y.slot end)
    local cars = {}
    for _, r in ipairs(MySQL.query.await('SELECT plate, vehicle, state, depotprice FROM player_vehicles WHERE citizenid = ?', { p.PlayerData.citizenid }) or {}) do
        if (tonumber(r.depotprice) or 0) == 0 then
            cars[#cars + 1] = { plate = r.plate, label = carLabel(r.vehicle), where = tonumber(r.state) == 1 and '차고' or '밖' }
        end
    end
    cb({ items = items, cars = cars, cash = p.PlayerData.money.cash or 0, bank = p.PlayerData.money.bank or 0 })
end)

RegisterNetEvent('bnd_trade:server:set', function(kind, a, b)
    local src = source
    local t = Trades[In[src] or 0]
    if not t or t.countdown then return end
    local o, p = t.offer[src], P(src)
    if kind == 'item' then
        local slot, amount = math.floor(tonumber(a) or 0), math.floor(tonumber(b) or 0)
        if amount <= 0 then o.items[slot] = nil
        else
            local it = Inv:GetItemBySlot(src, slot)
            if blocked(it) then return notify(src, '거래할 수 없는 물건이에요.', 'error') end
            o.items[slot] = { name = it.name, amount = math.min(amount, it.amount), info = it.info }
        end
    elseif kind == 'cash' or kind == 'bank' then
        local n = math.floor(tonumber(a) or 0)
        if n < 0 or n > Config.MaxMoney then return end
        if n > (p.PlayerData.money[kind] or 0) then return notify(src, kind == 'cash' and '현금이 모자라요.' or '은행 잔액이 모자라요.', 'error') end
        o[kind] = n
    elseif kind == 'car' then
        if not a or a == '' then o.car = nil
        else
            local r = ownedCar(src, a)
            if not r then return notify(src, '내 차가 아니에요.', 'error') end
            if (tonumber(r.depotprice) or 0) > 0 then return notify(src, '견인소에 있는 차는 거래할 수 없어요.', 'error') end
            o.car = { plate = r.plate, model = r.vehicle, label = carLabel(r.vehicle) }
        end
    else return end
    changed(t)
    push(t)
end)

--------------------------------------------------------------------------------
-- 바꾸기: 서버가 처음부터 다시 확인 → 한꺼번에
--------------------------------------------------------------------------------
local function findCar(plate)
    for _, v in ipairs(GetAllVehicles()) do
        if DoesEntityExist(v) and trim(GetVehicleNumberPlateText(v)) == plate then return v end
    end
end

-- 한쪽이 내놓을 것 확인 · 문제가 있으면 이유
local function check(src, o, dst, back)
    local p = P(src)
    if not p then return '상대가 없어요.' end
    for slot, e in pairs(o.items) do
        if (e.name == 'black_cash' or e.name == 'black_money' or e.name == 'dirty_money' or e.name == 'markedbills') and Player(src).state.dirtyLock then return '추격전이 끝날 때까지 검은돈은 거래할 수 없어요.' end
        local it = Inv:GetItemBySlot(src, slot)
        if not it or it.name ~= e.name or (it.amount or 0) < e.amount or blocked(it) then return ('%s 님 가방이 바뀌었어요.'):format(nameOf(src)) end
    end
    if (p.PlayerData.money.cash or 0) < o.cash then return ('%s 님 현금이 모자라요.'):format(nameOf(src)) end
    if (p.PlayerData.money.bank or 0) < o.bank then return ('%s 님 은행 잔액이 모자라요.'):format(nameOf(src)) end
    if o.car then
        local r = ownedCar(src, o.car.plate)
        if not r or (tonumber(r.depotprice) or 0) > 0 then return '거래할 차를 확인하지 못했어요.' end
        if tonumber(r.state) ~= 1 then
            local v = findCar(r.plate)
            if not v or #(GetEntityCoords(v) - GetEntityCoords(GetPlayerPed(src))) > Config.CarRange then return ('차 %s 가 가까이 없어요. (차고에 넣거나 가까이 가져오세요)'):format(r.plate) end
            for seat = -1, 6 do if GetPedInVehicleSeat(v, seat) ~= 0 then return ('차 %s 에 사람이 타 있어요.'):format(r.plate) end end
        end
    end
    -- 받는 사람 가방 공간 (내가 내놓는 무게만큼은 비는 걸로)
    local inW, outW = 0, 0
    for _, e in pairs(o.items) do inW = inW + (QBCore.Shared.Items[e.name] and QBCore.Shared.Items[e.name].weight or 0) * e.amount end
    for _, e in pairs(back.items) do outW = outW + (QBCore.Shared.Items[e.name] and QBCore.Shared.Items[e.name].weight or 0) * e.amount end
    if inW > (Inv:GetFreeWeight(dst) or 0) + outW then return ('%s 님 가방이 꽉 찼어요.'):format(nameOf(dst)) end
    return nil
end

local function execute(t)
    local A, B = t.a, t.b
    local why = (dist(A, B) > Config.KeepRange and '너무 멀어졌어요.') or check(A, t.offer[A], B, t.offer[B]) or check(B, t.offer[B], A, t.offer[A])
    if why then return false, why end
    local pA, pB = P(A), P(B)
    -- 1) 양쪽에서 빼기 (하나라도 실패하면 뺀 걸 돌려줘요)
    local taken = {}
    local function undo()
        for _, x in ipairs(taken) do
            if x.item then Inv:AddItem(x.src, x.item, x.amount, false, x.info, 'bnd-trade-undo')
            else P(x.src).Functions.AddMoney(x.money, x.amount, 'bnd-trade-undo') end
        end
    end
    for _, s in ipairs({ A, B }) do
        local o, p = t.offer[s], P(s)
        for slot, e in pairs(o.items) do
            if not Inv:RemoveItem(s, e.name, e.amount, slot, 'bnd-trade') then undo() return false, '물건을 옮기지 못했어요.' end
            taken[#taken + 1] = { src = s, item = e.name, amount = e.amount, info = e.info }
        end
        for _, m in ipairs({ 'cash', 'bank' }) do
            if o[m] > 0 then
                if not p.Functions.RemoveMoney(m, o[m], 'bnd-trade') then undo() return false, '돈을 옮기지 못했어요.' end
                taken[#taken + 1] = { src = s, money = m, amount = o[m] }
            end
        end
    end
    -- 2) 상대에게 주기 (가방이 꽉 차서 못 받으면 원래 주인에게)
    for _, s in ipairs({ A, B }) do
        local o, d = t.offer[s], (s == A and B or A)
        local pd = P(d)
        for _, e in pairs(o.items) do
            if not Inv:AddItem(d, e.name, e.amount, false, e.info, 'bnd-trade') then Inv:AddItem(s, e.name, e.amount, false, e.info, 'bnd-trade-back') end
        end
        for _, m in ipairs({ 'cash', 'bank' }) do if o[m] > 0 then pd.Functions.AddMoney(m, o[m], 'bnd-trade') end end
        if o.car then
            MySQL.update.await('UPDATE player_vehicles SET citizenid = ?, license = ? WHERE plate = ? AND citizenid = ?', { pd.PlayerData.citizenid, pd.PlayerData.license, o.car.plate, P(s).PlayerData.citizenid })
            if GetResourceState('qb-vehiclekeys') == 'started' then
                pcall(function() exports['qb-vehiclekeys']:RemoveKeys(s, o.car.plate) end)
                pcall(function() exports['qb-vehiclekeys']:GiveKeys(d, o.car.plate) end)
            end
        end
    end
    print(('[bnd_trade] %s(%s) ↔ %s(%s) 거래 완료'):format(nameOf(A), pA.PlayerData.citizenid, nameOf(B), pB.PlayerData.citizenid))
    return true
end

RegisterNetEvent('bnd_trade:server:lock', function(on)
    local src = source
    local t = Trades[In[src] or 0]
    if not t or t.countdown then return end
    t.lock[src] = on == true
    if not t.lock[src] then t.ok = {} end
    push(t)
end)

RegisterNetEvent('bnd_trade:server:confirm', function()
    local src = source
    local t = Trades[In[src] or 0]
    if not t or t.countdown or not (t.lock[t.a] and t.lock[t.b]) then return end
    t.ok[src] = true
    if t.ok[t.a] and t.ok[t.b] then
        local ver = t.ver
        t.countdown = Config.Countdown
        push(t)
        CreateThread(function()
            for i = Config.Countdown - 1, 0, -1 do
                Wait(1000)
                if Trades[t.id] ~= t or t.ver ~= ver then return end
                t.countdown = i
                push(t)
            end
            local ok, why = execute(t)
            close(t.id, nil, true)
            for _, s in ipairs({ t.a, t.b }) do notify(s, ok and '거래 완료!' or ('거래가 안 됐어요. ' .. (why or '')), ok and 'success' or 'error') end
        end)
    else push(t) end
end)

RegisterNetEvent('bnd_trade:server:cancel', function()
    local src = source
    local id = In[src]
    if id then close(id, ('%s 님이 거래를 취소했어요.'):format(nameOf(src))) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    Invites[src] = nil
    if In[src] then close(In[src], '상대가 나가서 거래가 취소됐어요.') end
end)

-- 멀어지거나 차에 타면 취소 (카운트다운 중이 아니면)
CreateThread(function()
    while true do
        Wait(1000)
        for id, t in pairs(Trades) do
            if not t.countdown and (dist(t.a, t.b) > Config.KeepRange or GetVehiclePedIsIn(GetPlayerPed(t.a), false) ~= 0 or GetVehiclePedIsIn(GetPlayerPed(t.b), false) ~= 0) then
                close(id, '너무 멀어지거나 차에 타서 거래가 취소됐어요.')
            end
        end
    end
end)
