local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function itemInfo(item) return (QBCore.Shared.Items or {})[item] end
local function won(n) local s = tostring(math.floor(n)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end

--------------------------------------------------------------------------------
-- 자리 (points.json) · 이벤트 켜짐 · 하루 개수
--------------------------------------------------------------------------------
local Points = {}      -- { id, x, y, z, h }
do
    local raw = LoadResourceFile(RES, 'points.json')
    local ok, t = pcall(function() return raw and json.decode(raw) end)
    if ok and type(t) == 'table' then Points = t end
end
local Trees = {}       -- 큰 트리 { x, y, z, h }
do
    local raw = LoadResourceFile(RES, 'trees.json')
    local ok, t = pcall(function() return raw and json.decode(raw) end)
    if ok and type(t) == 'table' then Trees = t end
end
local function saveTrees() SaveResourceFile(RES, 'trees.json', json.encode(Trees, { indent = true }), -1) end
local function savePoints() SaveResourceFile(RES, 'points.json', json.encode(Points, { indent = true }), -1) end
local function nextPointId()
    local m = 0
    for _, p in ipairs(Points) do m = math.max(m, p.id or 0) end
    return m + 1
end

local On = GetResourceKvpInt('on') == 1
local function today() return os.date('!%Y-%m-%d', os.time() + 9 * 3600) end   -- 한국 날짜
local Daily = { day = today(), n = {} }
do
    local ok, t = pcall(function() return json.decode(GetResourceKvpString('daily') or '') end)
    if ok and type(t) == 'table' and t.day == Daily.day and type(t.n) == 'table' then Daily = t end
end
local function opened(cid)
    if Daily.day ~= today() then Daily = { day = today(), n = {} } end
    return Daily.n[cid] or 0
end
local function addOpened(cid)
    Daily.n[cid] = opened(cid) + 1
    SetResourceKvp('daily', json.encode(Daily))
    return Daily.n[cid]
end

--------------------------------------------------------------------------------
-- 지금 나와 있는 상자
--------------------------------------------------------------------------------
local Boxes, BoxSeq, NextAt, LastUsed = {}, 0, 0, {}   -- Boxes[id] = { id, point, x, y, z, h, model } · LastUsed[자리] = 방금 열린 자리
local Rolls = {}   -- Rolls[상자] = 나올 보상 (가방이 꽉 차서 못 열어도 다시 뽑지 않아요)

local function syncTrees(to) TriggerClientEvent('bnd_xmas:client:trees', to or -1, On and Trees or {}) end
local function sync(to) TriggerClientEvent('bnd_xmas:client:boxes', to or -1, On and Boxes or {}) end
local function countBoxes() local n = 0 for _ in pairs(Boxes) do n = n + 1 end return n end
local function shuffle(t) for i = #t, 2, -1 do local j = math.random(i) t[i], t[j] = t[j], t[i] end return t end

local function fill()
    if not On then return 0 end
    local used = {}
    for _, b in pairs(Boxes) do used[b.point] = true end
    local fresh, again = {}, {}
    for _, p in ipairs(Points) do
        if not used[p.id] then
            if LastUsed[p.id] then again[#again + 1] = p else fresh[#fresh + 1] = p end
        end
    end
    shuffle(fresh) shuffle(again)
    for _, p in ipairs(again) do fresh[#fresh + 1] = p end   -- 방금 열린 자리는 다른 자리가 없을 때만
    local added = 0
    for i = 1, math.min(#fresh, (Config.ActiveCount or 10) - countBoxes()) do
        local p = fresh[i]
        BoxSeq = BoxSeq + 1
        -- 지도 원의 가운데: 상자에서 아무 쪽으로 반지름의 20~80% 비켜 둬요 (상자는 항상 원 안)
        local a, d = math.random() * 2 * math.pi, (0.2 + math.random() * 0.6) * (Config.AreaRadius or 100.0)
        Boxes[tostring(BoxSeq)] = { id = tostring(BoxSeq), point = p.id, x = p.x, y = p.y, z = p.z, h = p.h, ax = p.x + math.cos(a) * d, ay = p.y + math.sin(a) * d, model = Config.Models[math.random(#Config.Models)] }
        added = added + 1
    end
    LastUsed = {}
    return added
end

local function start()
    On, Boxes, Rolls, LastUsed = true, {}, {}, {}
    SetResourceKvpInt('on', 1)
    fill()
    NextAt = os.time() + (Config.RespawnMinutes or 10) * 60
    sync()
    syncTrees()
end
local function stop()
    On, Boxes, Rolls = false, {}, {}
    SetResourceKvpInt('on', 0)
    sync()
    syncTrees()
end

CreateThread(function()
    Wait(1500)   -- F9 설정이 먼저 들어오게
    if On then start() end
    while true do
        Wait(5000)
        if On and os.time() >= NextAt then
            NextAt = os.time() + (Config.RespawnMinutes or 10) * 60
            if fill() > 0 then sync() end
        end
    end
end)

RegisterNetEvent('bnd_xmas:server:sync', function() local src = source sync(src) syncTrees(src) end)

--------------------------------------------------------------------------------
-- 보상 뽑기 · 주기
--------------------------------------------------------------------------------
local function roll()
    local total = 0
    for _, r in ipairs(Config.Rewards) do total = total + (r.chance or 0) end
    local x, got = math.random() * total, Config.Rewards[#Config.Rewards]
    for _, r in ipairs(Config.Rewards) do
        x = x - (r.chance or 0)
        if x < 0 then got = r break end
    end
    local items = {}
    if got.items then
        local pool = {}
        for _, it in ipairs(got.items) do if itemInfo(it) then pool[#pool + 1] = it end end
        shuffle(pool)
        for i = 1, math.min(got.pick or 1, #pool) do items[#items + 1] = pool[i] end
    end
    return { label = got.label, items = items, cash = got.cash, carMax = got.carMax }
end

-- 다 들어가는지: 무게 합 · 빈칸 (겹치는 물건도 한 칸으로 넉넉하게 계산)
local function fits(src, items)
    local w = 0
    for _, it in ipairs(items) do w = w + ((itemInfo(it) or {}).weight or 0) end
    if (exports['qb-inventory']:GetFreeWeight(src) or 0) < w then return false, '가방이 너무 무거워요. 비우고 다시 열어 주세요.' end
    local _, free = exports['qb-inventory']:GetSlots(src)
    if (free or 0) < #items then return false, ('가방에 빈칸이 %d개 있어야 해요.'):format(#items) end
    return true
end

local function give(src, item)
    if exports['qb-inventory']:AddItem(src, item, 1, false, nil, 'bnd_xmas') then
        TriggerClientEvent('qb-inventory:client:ItemBox', src, itemInfo(item), 'add', 1)
        return true
    end
    print(('^1[bnd_xmas] %s 에게 %s 를 넣지 못했어요^7'):format(GetPlayerName(src) or src, item))
    return false
end

local function canUse(src, box)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not On or not box then return nil end
    local md = P.PlayerData.metadata or {}
    if md.isdead or md.inlaststand or md.ishandcuffed then return nil end
    if #(GetEntityCoords(GetPlayerPed(src)) - vector3(box.x, box.y, box.z)) > (Config.OpenDistance or 1.8) + 2.0 then return nil, '선물상자에서 너무 멀어요.' end
    local limit = Config.DailyLimit or 0
    if limit > 0 and opened(P.PlayerData.citizenid) >= limit then return nil, ('오늘은 선물상자를 다 열었어요. (하루 %d개) 내일 또 찾아보세요!'):format(limit) end
    return P
end

local Opening = {}   -- [src] = { id, at }
RegisterNetEvent('bnd_xmas:server:begin', function(id)
    local src = source
    id = tostring(id)
    local P, why = canUse(src, Boxes[id])
    if not P then
        if why then notify(src, why, 'error') end
        return
    end
    Opening[src] = { id = id, at = GetGameTimer() }
    TriggerClientEvent('bnd_xmas:client:open', src, id)
end)

RegisterNetEvent('bnd_xmas:server:finish', function(id)
    local src = source
    id = tostring(id)
    local o = Opening[src]
    Opening[src] = nil
    if not o or o.id ~= id or GetGameTimer() - o.at < (Config.OpenSeconds or 3) * 1000 - 400 then return end
    local box = Boxes[id]
    if not box then return notify(src, '다른 사람이 먼저 열었어요!', 'error') end
    local P, why = canUse(src, box)
    if not P then
        if why then notify(src, why, 'error') end
        return
    end
    local r = Rolls[id] or roll()
    Rolls[id] = r
    local items = {}
    for _, it in ipairs(Config.Always) do if itemInfo(it) then items[#items + 1] = it end end
    for _, it in ipairs(r.items) do items[#items + 1] = it end
    local ok, reason = fits(src, items)
    if not ok then return notify(src, reason, 'error', 8000) end

    -- 여기부터 이 상자는 내 것 (두 번 못 열게 먼저 지워요)
    Boxes[id], Rolls[id] = nil, nil
    LastUsed[box.point] = true
    local cid = P.PlayerData.citizenid
    local n = addOpened(cid)
    TriggerClientEvent('bnd_xmas:client:remove', -1, id)

    for _, it in ipairs(items) do give(src, it) end
    local got = {}
    for _, it in ipairs(r.items) do got[#got + 1] = itemInfo(it).label or it end
    local cash, carText = r.cash, nil
    if r.carMax then
        local okC, car = pcall(function() return exports['bnd_dealer']:GiveRandomCar(src, r.carMax, 'bnd-xmas') end)
        if okC and type(car) == 'table' then
            carText = ('%s (번호판 %s) · %s에 있어요'):format(car.name, car.plate, car.garage)
        else
            if not okC then print('^1[bnd_xmas] 차를 주지 못해서 현금으로 줬어요: ' .. tostring(car) .. '^7') end
            cash = Config.CarFallbackCash
        end
    end
    if cash and cash > 0 then P.Functions.AddMoney('cash', cash, 'bnd-xmas') got[#got + 1] = '현금 ' .. won(cash) end
    if carText then got[#got + 1] = carText end
    local left = (Config.DailyLimit or 0) > 0 and (' (오늘 %d/%d)'):format(n, Config.DailyLimit) or ''
    notify(src, ('메리 크리스마스! 선물: %s%s'):format(table.concat(got, ' · '), left), 'success', carText and 15000 or 9000)
    print(('[bnd_xmas] %s(%s) 선물: %s - %s'):format(GetPlayerName(src) or src, cid, r.label, table.concat(got, ', ')))
end)
AddEventHandler('playerDropped', function() Opening[source] = nil end)

--------------------------------------------------------------------------------
-- 관리자 명령
--------------------------------------------------------------------------------
local function nearestPoint(src, max)
    local c = GetEntityCoords(GetPlayerPed(src))
    local best, bd
    for i, p in ipairs(Points) do
        local d = #(c - vector3(p.x, p.y, p.z))
        if d <= max and (not bd or d < bd) then best, bd = i, d end
    end
    return best
end

QBCore.Commands.Add('선물추가', '지금 서 있는 자리를 선물상자 자리로 저장 (관리자)', {}, false, function(src)
    if nearestPoint(src, 2.0) then return notify(src, '2m 안에 이미 선물 자리가 있어요.', 'error') end
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    Points[#Points + 1] = { id = nextPointId(), x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
    savePoints()
    if fill() > 0 then sync() end
    TriggerClientEvent('bnd_xmas:client:points', src, Points, false)
    notify(src, ('선물 자리를 저장했어요. (모두 %d곳%s)'):format(#Points, On and '' or ' · /크리스마스 시작 으로 켜세요'), 'success')
end, 'admin')

QBCore.Commands.Add('선물삭제', '가장 가까운 선물상자 자리 지우기 (관리자, 5m 안)', {}, false, function(src)
    local i = nearestPoint(src, 5.0)
    if not i then return notify(src, '5m 안에 선물 자리가 없어요. /선물보기 로 찾아보세요.', 'error') end
    local id = Points[i].id
    table.remove(Points, i)
    savePoints()
    for bid, b in pairs(Boxes) do if b.point == id then Boxes[bid], Rolls[bid] = nil, nil end end
    fill()
    sync()
    TriggerClientEvent('bnd_xmas:client:points', src, Points, false)
    notify(src, ('선물 자리를 지웠어요. (남은 자리 %d곳)'):format(#Points), 'success')
end, 'admin')

QBCore.Commands.Add('선물보기', '저장한 선물상자 자리를 내 지도에 보기 · 끄기 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_xmas:client:points', src, Points, true)
    notify(src, ('선물 자리 %d곳 · 지금 나와 있는 상자 %d개'):format(#Points, countBoxes()), 'primary')
end, 'admin')

-- 큰 트리: 이벤트가 꺼져 있으면 놓은 관리자에게만 미리 보여요
local function showTrees(src) if On then syncTrees() else TriggerClientEvent('bnd_xmas:client:trees', src, Trees) end end
QBCore.Commands.Add('트리추가', '바라보는 방향 앞에 큰 크리스마스 트리 놓기 (관리자)', {}, false, function(src)
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r, d = math.rad(h), Config.BigTreeAhead or 4.0
    Trees[#Trees + 1] = { x = c.x - math.sin(r) * d, y = c.y + math.cos(r) * d, z = c.z, h = h }
    saveTrees()
    showTrees(src)
    notify(src, ('큰 트리를 놓았어요. (모두 %d그루%s)'):format(#Trees, On and '' or ' · 지금은 나만 보여요, 이벤트를 시작하면 모두에게 보여요'), 'success', 8000)
end, 'admin')

QBCore.Commands.Add('트리삭제', '가장 가까운 큰 크리스마스 트리 지우기 (관리자, 15m 안)', {}, false, function(src)
    local c, best, bd = GetEntityCoords(GetPlayerPed(src)), nil, 15.0
    for i, t in ipairs(Trees) do
        local d = #(c - vector3(t.x, t.y, t.z))
        if d <= bd then best, bd = i, d end
    end
    if not best then return notify(src, '15m 안에 큰 트리가 없어요.', 'error') end
    table.remove(Trees, best)
    saveTrees()
    showTrees(src)
    notify(src, ('큰 트리를 지웠어요. (남은 트리 %d그루)'):format(#Trees), 'success')
end, 'admin')

QBCore.Commands.Add('크리스마스', '크리스마스 이벤트 시작 · 종료 (관리자)', { { name = '시작/종료', help = '비워 두면 지금 상태' } }, false, function(src, args)
    local a = tostring(args[1] or '')
    if a == '시작' then
        if #Points == 0 then return notify(src, '선물 자리가 없어요. 먼저 원하는 곳에 서서 /선물추가 를 해 주세요.', 'error', 8000) end
        start()
        TriggerClientEvent('QBCore:Notify', -1, '메리 크리스마스! 선누도 곳곳에 선물상자가 숨겨져 있어요.' .. (Config.ShowArea and ' 근처에 가면 지도에 원이 떠요. 그 안을 찾아보세요!' or ' 찾아서 열어 보세요!'), 'success', 15000)
        notify(src, ('선물상자 %d개가 나왔어요.'):format(countBoxes()), 'primary')
    elseif a == '종료' then
        stop()
        TriggerClientEvent('QBCore:Notify', -1, '크리스마스 선물상자 이벤트가 끝났어요. 모두 즐거운 연말 보내세요!', 'primary', 10000)
    else
        notify(src, ('이벤트 %s · 자리 %d곳 · 나와 있는 상자 %d개. /크리스마스 시작 · /크리스마스 종료'):format(On and '켜짐' or '꺼짐', #Points, countBoxes()), 'primary', 8000)
    end
end, 'admin')
